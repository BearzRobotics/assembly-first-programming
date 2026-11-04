; Challenge: five tiers. SIMPLIFIED book rule:
;   3-5 -> -2   6-8 -> -1   9-12 -> 0   13-15 -> +1   16-18 -> +2
default rel
global _start

section .data
score: db 13

m_m2: db "Modifier: -2", 10
m_m2_len: equ $ - m_m2
m_m1: db "Modifier: -1", 10
m_m1_len: equ $ - m_m1
m_0:  db "Modifier: 0", 10
m_0_len: equ $ - m_0
m_p1: db "Modifier: +1", 10
m_p1_len: equ $ - m_p1
m_p2: db "Modifier: +2", 10
m_p2_len: equ $ - m_p2

section .text
_start:
    movzx eax, byte [score]
    cmp   eax, 6
    jb    .m2               ; < 6
    cmp   eax, 9
    jb    .m1               ; 6..8
    cmp   eax, 13
    jb    .zero             ; 9..12
    cmp   eax, 16
    jb    .p1               ; 13..15
    mov   rsi, m_p2         ; 16..18
    mov   edx, m_p2_len
    jmp   .print
.m2:
    mov   rsi, m_m2
    mov   edx, m_m2_len
    jmp   .print
.m1:
    mov   rsi, m_m1
    mov   edx, m_m1_len
    jmp   .print
.zero:
    mov   rsi, m_0
    mov   edx, m_0_len
    jmp   .print
.p1:
    mov   rsi, m_p1
    mov   edx, m_p1_len
.print:
    mov   eax, 1
    mov   edi, 1
    syscall
    mov   eax, 60
    xor   edi, edi
    syscall
