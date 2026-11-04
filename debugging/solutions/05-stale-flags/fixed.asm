; fixed.asm - simplified modifier rule (3-8 -> -1, 9-12 -> 0, 13-18 -> +1).
; The counter is moved so no flag-changing instruction sits between cmp and jae.
; Build: make    Run: ./broken
default rel
global _start

section .data
score: db 9
checks: dd 0

msg_minus: db "Modifier: -1", 10
msg_minus_len: equ $ - msg_minus
msg_zero:  db "Modifier: 0", 10
msg_zero_len: equ $ - msg_zero
msg_plus:  db "Modifier: +1", 10
msg_plus_len: equ $ - msg_plus

section .text
_start:
    movzx eax, byte [score]
    cmp   eax, 9
    jb    .low
    add   dword [checks], 1     ; count how many comparisons we made
    cmp   eax, 13
    jae   .high

    mov   rsi, msg_zero
    mov   edx, msg_zero_len
    jmp   .print
.low:
    mov   rsi, msg_minus
    mov   edx, msg_minus_len
    jmp   .print
.high:
    mov   rsi, msg_plus
    mov   edx, msg_plus_len
.print:
    mov   eax, 1
    mov   edi, 1
    syscall

    mov   eax, 60
    xor   edi, edi
    syscall
