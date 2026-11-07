.intel_syntax noprefix

.globl _start
.data
w:      .long 0xAABBCCDD
h:      .word 0x0102
d:      .long 1
.text
_start:
    mov eax, 60
    xor edi, edi
    syscall
