; broken.asm - average of six ability scores. It crashes. Find out why.
; Build: make    Run: ./broken
default rel
global _start

section .data
scores: db 10, 12, 14, 9, 15, 11

section .text
_start:
    xor   eax, eax                  ; running total = 0
    movzx edx, byte [scores]        ; use edx as the scratch register
    add   eax, edx
    movzx edx, byte [scores + 1]
    add   eax, edx
    movzx edx, byte [scores + 2]
    add   eax, edx
    movzx edx, byte [scores + 3]
    add   eax, edx
    movzx edx, byte [scores + 4]
    add   eax, edx
    movzx edx, byte [scores + 5]
    add   eax, edx                  ; eax = 71

    mov   ecx, 6
    div   ecx                       ; average = eax / ecx

    mov   edi, eax
    mov   eax, 60
    syscall
