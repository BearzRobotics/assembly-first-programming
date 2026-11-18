# Challenge: five tiers. SIMPLIFIED book rule:
#   3-5 -> -2   6-8 -> -1   9-12 -> 0   13-15 -> +1   16-18 -> +2
.intel_syntax noprefix

.globl _start

.data
score:  .byte 13

m_m2:   .ascii "Modifier: -2\n"
.equ m_m2_len, . - m_m2
m_m1:   .ascii "Modifier: -1\n"
.equ m_m1_len, . - m_m1
m_0:    .ascii "Modifier: 0\n"
.equ m_0_len, . - m_0
m_p1:   .ascii "Modifier: +1\n"
.equ m_p1_len, . - m_p1
m_p2:   .ascii "Modifier: +2\n"
.equ m_p2_len, . - m_p2

.text
_start:
    movzx eax, byte ptr [rip + score]
    cmp   eax, 6
    jb    .L_start_m2       # < 6
    cmp   eax, 9
    jb    .L_start_m1       # 6..8
    cmp   eax, 13
    jb    .L_start_zero     # 9..12
    cmp   eax, 16
    jb    .L_start_p1       # 13..15
    mov   rsi, offset m_p2  # 16..18
    mov   edx, offset m_p2_len
    jmp   .L_start_print
.L_start_m2:
    mov   rsi, offset m_m2
    mov   edx, offset m_m2_len
    jmp   .L_start_print
.L_start_m1:
    mov   rsi, offset m_m1
    mov   edx, offset m_m1_len
    jmp   .L_start_print
.L_start_zero:
    mov   rsi, offset m_0
    mov   edx, offset m_0_len
    jmp   .L_start_print
.L_start_p1:
    mov   rsi, offset m_p1
    mov   edx, offset m_p1_len
.L_start_print:
    mov   eax, 1
    mov   edi, 1
    syscall
    mov   eax, 60
    xor   edi, edi
    syscall
