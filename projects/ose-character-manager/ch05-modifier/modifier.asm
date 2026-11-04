; modifier.asm - OSE character manager, Chapter 5: ability-score modifier.
; SIMPLIFIED RULE (this book's own, not the OSE table):
;     3-8  -> -1      9-12 -> 0      13-18 -> +1
; Change `score` and rebuild to try other values.
default rel
global _start

section .data
score: db 13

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
    jb    .low              ; score < 9 (unsigned "below")
    cmp   eax, 13
    jae   .high             ; score >= 13 (unsigned "above or equal")

    mov   rsi, msg_zero     ; otherwise 9..12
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
    mov   eax, 1            ; write(1, rsi, edx)
    mov   edi, 1
    syscall

    mov   eax, 60
    xor   edi, edi
    syscall
