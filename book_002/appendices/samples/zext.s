.intel_syntax noprefix
.globl _start
.text
_start:
    mov rax, -1            # all 64 bits set
    mov eax, 1             # a 32-bit write: the upper half is cleared
    shr rax, 32            # what is left in bits 32..63?
    mov rdi, rax
    mov eax, 60            # exit(rdi)
    syscall
