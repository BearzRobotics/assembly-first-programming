default rel
global _start
section .data
w: dd 0xAABBCCDD
h: dw 0x0102
d: dd 1
section .text
_start:
    mov eax, 60
    xor edi, edi
    syscall
