default rel
global _start
section .data
scores: db 10, 12, 14, 9, 15, 11
section .text
_start:
    movzx eax, byte [scores]
    mov   ebx, 2
    imul  eax, ebx
    mov   edi, eax
    mov   eax, 60
    syscall
