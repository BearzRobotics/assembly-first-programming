; Exercise 1: max2(edi, esi) -> eax = the larger (unsigned)
default rel
global _start
section .text
max2:
    mov   eax, edi
    cmp   esi, edi
    jbe   .done                 ; esi <= edi: keep edi
    mov   eax, esi
.done:
    ret
_start:
    mov   edi, 7
    mov   esi, 12
    call  max2                  ; 12
    mov   ebx, eax
    mov   edi, 200
    mov   esi, 3
    call  max2                  ; 200
    mov   edi, eax              ; exit status = 200; GDB: rbx = 12
    mov   eax, 60
    syscall
