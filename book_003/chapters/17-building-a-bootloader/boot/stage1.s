# stage1.s: the boot sector (512 bytes, loaded by the BIOS at 0000:7C00). Real-mode code: it has to be assembly.
# It does one job: ask the BIOS (INT 13h, extended read) to copy the rest of the disk into memory, then jump to it.
.code16
.intel_syntax noprefix

.text
.globl _start
_start:
    cli
    xor   ax, ax
    mov   ds, ax
    mov   es, ax
    mov   ss, ax
    mov   sp, 0x7C00                # stack grows down from the sector
    sti
    cld
    mov   [drive], dl               # the BIOS passes the boot drive in dl

    # three reads (a DAP = "disk address packet" says what to read and where to put it)
    mov   si, offset dap_loader     # LBA 1..64   -> 0000:7E00   (entry code + Zig loader)
    call  read
    mov   si, offset dap_kernel1    # LBA 65..128 -> 2000:0000
    call  read
    mov   si, offset dap_kernel2    # LBA 129..192 -> 2800:0000
    call  read
    mov   si, offset dap_kernel3    # LBA 193..256 -> 3000:0000
    call  read
    mov   si, offset dap_cmdline    # LBA 257      -> 0000:7000   (the command line, NUL terminated)
    call  read
    mov   dl, [drive]
    mov   ax, 0x7E00
    jmp   ax                        # run what we loaded

# read(si = DAP): INT 13h function 42h. Carry set means failure.
read:
    mov   ah, 0x42
    mov   dl, [drive]
    int   0x13
    jc    fail
    ret

fail:
    mov   si, offset msg
.Lp:
    lodsb
    test  al, al
    jz    .Lhalt
    mov   ah, 0x0E
    mov   bx, 7
    int   0x10
    jmp   .Lp
.Lhalt:
    hlt
    jmp   .Lhalt

drive: .byte 0
msg:   .asciz "disk read error"

.balign 4
dap_loader:  .byte 0x10, 0; .word 64; .word 0x7E00, 0x0000; .quad 1
dap_kernel1: .byte 0x10, 0; .word 64; .word 0x0000, 0x2000; .quad 65
dap_kernel2: .byte 0x10, 0; .word 64; .word 0x0000, 0x2800; .quad 129
dap_kernel3: .byte 0x10, 0; .word 64; .word 0x0000, 0x3000; .quad 193
dap_cmdline: .byte 0x10, 0; .word 1;  .word 0x7000, 0x0000; .quad 257

.org 510
.word 0xAA55
