# Documentation exercise 2 (Chapter 28): what does GetMemoryMap do when the buffer is too small? (UEFI specification, section 7.2.)
# Called with a buffer size of 0, it must return EFI_BUFFER_TOO_SMALL (a status with the top bit set: an error) and write the size it
# needs into the size variable. The status is printed as a 64-bit hexadecimal number.
.intel_syntax noprefix
.include "uefi.inc"
.globl efi_main
.data
t_a:     .asciz "status: "
t_b:     .asciz "\nsize needed: "
t_c:     .asciz " bytes\n"
.section .bss,"bw"
.balign 16
msize:   .zero 8
mkey:    .zero 8
dsize:   .zero 8
dver:    .zero 8
buf:     .zero 16
.text
efi_main:
    push  rbx
    sub   rsp, 48                   # push: a multiple of 16; 32 shadow + the fifth argument at [rsp + 32]
    call  uefi_init
    mov   qword ptr [rip + msize], 0
    lea   rcx, [rip + msize]
    lea   rdx, [rip + buf]
    lea   r8, [rip + mkey]
    lea   r9, [rip + dsize]
    lea   rax, [rip + dver]
    mov   [rsp + 32], rax
    mov   rax, [rip + bs]
    call  [rax + BS_GET_MEMORY_MAP]
    mov   rbx, rax
    lea   rcx, [rip + t_a]
    call  puta
    mov   rcx, rbx
    call  put_hex
    lea   rcx, [rip + t_b]
    call  puta
    mov   rcx, [rip + msize]
    call  put_dec
    lea   rcx, [rip + t_c]
    call  puta
    xor   eax, eax
    add   rsp, 48
    pop   rbx
    ret
