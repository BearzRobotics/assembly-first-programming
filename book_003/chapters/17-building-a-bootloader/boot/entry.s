# entry.s: runs at 0x7E00 in REAL mode, then takes the processor through protected mode into long mode and calls the
# Zig loader. This is the part that Zig cannot express: switching modes needs instructions in a particular order in a
# particular mode (lgdt, mov cr0, a far jump to change the code-segment size, wrmsr). Everything after the final `call` is Zig.
#
# What it leaves in memory (documented in the chapter):  0x1000-0x3FFF page tables,  0x6000 the BIOS memory map (E820),
# 0x7000 the command line,  0x7E00 this code,  0x8E00 the Zig loader,  0x20000 the kernel file,  0x1F000 the stack top.
.intel_syntax noprefix
.set TABLE,   0x6000
.set LOADER,  0x8E00
.set STACK,   0x1F000
.set PML4,    0x1000
.set PDPT,    0x2000
.set PD,      0x3000

.text
.code16
.globl entry
entry:
    cli
    # --- BIOS memory map: INT 15h, EAX=E820h, repeated until EBX comes back 0. Entries are 24 bytes at TABLE+16.
    xor   ax, ax
    mov   es, ax
    mov   di, TABLE + 16
    xor   ebx, ebx
    xor   ebp, ebp
.Le820:
    mov   eax, 0xE820
    mov   edx, 0x534D4150           # 'SMAP'
    mov   ecx, 24
    mov   dword ptr es:[di + 20], 1
    int   0x15
    jc    .Le820done
    cmp   eax, 0x534D4150
    jne   .Le820done
    test  ecx, ecx
    jz    .Lnext
    inc   ebp
    add   di, 24
.Lnext:
    test  ebx, ebx
    jnz   .Le820
.Le820done:
    mov   dword ptr es:[TABLE], ebp  # number of entries

    # --- A20 line (the "fast" way: system control port A, bit 1)
    in    al, 0x92
    or    al, 2
    out   0x92, al

    # --- protected mode
    lgdt  [gdt_descriptor]
    mov   eax, cr0
    or    eax, 1
    mov   cr0, eax
    ljmp  0x08, offset pm32

.code32
pm32:
    mov   ax, 0x10
    mov   ds, ax
    mov   es, ax
    mov   ss, ax
    # --- page tables: identity-map the first 1 GiB with 2 MiB pages
    mov   edi, PML4
    xor   eax, eax
    mov   ecx, 3 * 1024              # three 4 KiB tables = 3072 dwords
    rep   stosd
    mov   dword ptr [PML4], PDPT + 3        # present, writable
    mov   dword ptr [PDPT], PD + 3
    mov   edi, PD
    mov   eax, 0x83                         # present, writable, 2 MiB page
    mov   ecx, 512
.Lpd:
    mov   [edi], eax
    add   eax, 0x200000
    add   edi, 8
    loop  .Lpd
    # --- long mode: PAE on, CR3, EFER.LME, paging on
    mov   eax, cr4
    or    eax, 0x20
    mov   cr4, eax
    mov   eax, PML4
    mov   cr3, eax
    mov   ecx, 0xC0000080
    rdmsr
    or    eax, 0x100
    wrmsr
    mov   eax, cr0
    or    eax, 0x80000000
    mov   cr0, eax
    ljmp  0x18, offset lm64

.code64
lm64:
    xor   eax, eax
    mov   ds, ax
    mov   es, ax
    mov   ss, ax
    mov   rsp, STACK
    mov   rax, LOADER
    call  rax                        # the Zig loader: it never returns
.Lhang:
    hlt
    jmp   .Lhang

.balign 8
gdt:
    .quad 0                          # 0x00 null
    .quad 0x00CF9A000000FFFF         # 0x08 32-bit code, base 0, limit 4 GiB
    .quad 0x00CF92000000FFFF         # 0x10 data
    .quad 0x00AF9A000000FFFF         # 0x18 64-bit code (L bit set)
gdt_descriptor:
    .word gdt_descriptor - gdt - 1
    .long gdt
