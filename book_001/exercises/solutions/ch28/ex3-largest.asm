# Exercise 3 (Chapter 28): find the largest region of Conventional memory in the memory map and print where it starts and how big it is.
# GetMemoryMap(&size, buffer, &key, &descriptor_size, &version) fills the buffer with descriptors; the stride is the descriptor size the
# firmware reports (48 bytes here), NOT sizeof(EFI_MEMORY_DESCRIPTOR) as you may have read it. Type at +0, PhysicalStart at +8,
# NumberOfPages at +24.
.intel_syntax noprefix
.include "uefi.inc"
.globl efi_main
.data
t_a:     .asciz "Largest Conventional region: starts at "
t_b:     .asciz ", "
t_c:     .asciz " pages\n"
t_none:  .asciz "no Conventional memory?\n"
.section .bss,"bw"
.balign 16
mapbuf:  .zero 16384
msize:   .zero 8
mkey:    .zero 8
dsize:   .zero 8
dver:    .zero 8
.text
efi_main:
    push  rbx
    push  rsi
    push  rdi
    push  r12
    sub   rsp, 40                   # 4 pushes + 8 at entry = 8 mod 16; 40 more: a multiple of 16
    call  uefi_init
    mov   qword ptr [rip + msize], 16384
    lea   rcx, [rip + msize]
    lea   rdx, [rip + mapbuf]
    lea   r8, [rip + mkey]
    lea   r9, [rip + dsize]
    lea   rax, [rip + dver]
    mov   [rsp + 32], rax
    mov   rax, [rip + bs]
    call  [rax + BS_GET_MEMORY_MAP]
    test  rax, rax
    jnz   .Ldone
    mov   rax, [rip + msize]
    xor   edx, edx
    div   qword ptr [rip + dsize]
    mov   r12, rax                  # descriptors
    lea   rsi, [rip + mapbuf]
    xor   edi, edi                  # best pages so far
    xor   ebx, ebx                  # its start
.Lscan:
    test  r12, r12
    jz    .Lreport
    cmp   dword ptr [rsi], 7        # EfiConventionalMemory
    jne   .Lnext
    mov   rax, [rsi + 24]
    cmp   rax, rdi
    jbe   .Lnext
    mov   rdi, rax
    mov   rbx, [rsi + 8]
.Lnext:
    add   rsi, [rip + dsize]
    dec   r12
    jmp   .Lscan
.Lreport:
    test  rdi, rdi
    jz    .Lnone
    lea   rcx, [rip + t_a]
    call  puta
    mov   rcx, rbx
    call  put_hex
    lea   rcx, [rip + t_b]
    call  puta
    mov   rcx, rdi
    call  put_dec
    lea   rcx, [rip + t_c]
    call  puta
    jmp   .Ldone
.Lnone:
    lea   rcx, [rip + t_none]
    call  puta
.Ldone:
    xor   eax, eax
    add   rsp, 40
    pop   r12
    pop   rdi
    pop   rsi
    pop   rbx
    ret
