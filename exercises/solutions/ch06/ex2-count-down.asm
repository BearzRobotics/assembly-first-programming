; Exercise 2: count down instead of up. dec sets ZF, so no cmp is needed.
default rel
global _start
section .data
scores: db 10, 12, 14, 9, 15, 11
section .text
_start:
    xor   eax, eax
    mov   ecx, 6                        ; ecx = number of scores left
.next:
    movzx edx, byte [scores + rcx - 1]  ; last score first
    add   eax, edx
    dec   ecx
    jnz   .next                         ; repeat until ecx reaches 0
    mov   edi, eax
    mov   eax, 60
    syscall
