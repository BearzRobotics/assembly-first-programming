# modifier.asm - OSE character manager, Chapter 5: ability-score modifier.
# SIMPLIFIED RULE (this book's own, not the OSE table):
#     3-8  -> -1      9-12 -> 0      13-18 -> +1
# Change `score` and rebuild to try other values.
.intel_syntax noprefix

.globl _start

.data
score:  .byte 13

msg_minus: .ascii "Modifier: -1\n"
.equ msg_minus_len, . - msg_minus
msg_zero: .ascii "Modifier: 0\n"
.equ msg_zero_len, . - msg_zero
msg_plus: .ascii "Modifier: +1\n"
.equ msg_plus_len, . - msg_plus

.text
_start:
    movzx eax, byte ptr [rip + score]
    cmp   eax, 9
    jb    .L_start_low      # score < 9 (unsigned "below")
    cmp   eax, 13
    jae   .L_start_high     # score >= 13 (unsigned "above or equal")

    mov   rsi, offset msg_zero # otherwise 9..12
    mov   edx, offset msg_zero_len
    jmp   .L_start_print
.L_start_low:
    mov   rsi, offset msg_minus
    mov   edx, offset msg_minus_len
    jmp   .L_start_print
.L_start_high:
    mov   rsi, offset msg_plus
    mov   edx, offset msg_plus_len
.L_start_print:
    mov   eax, 1            # write(1, rsi, edx)
    mov   edi, 1
    syscall

    mov   eax, 60
    xor   edi, edi
    syscall
