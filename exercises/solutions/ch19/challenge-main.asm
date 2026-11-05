default rel
global _start
extern ping
section .text
_start:
    mov edi, 4
    call ping            ; 4 + 3 + 2 + 1 = 10
    mov edi, eax
    mov eax, 60
    syscall
