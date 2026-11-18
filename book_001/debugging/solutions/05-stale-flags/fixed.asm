# fixed.asm - simplified modifier rule (3-8 -> -1, 9-12 -> 0, 13-18 -> +1).
# The counter is moved so no flag-changing instruction sits between cmp and jae.
# Build: make    Run: ./broken
.intel_syntax noprefix

.globl _start

.data
score:  .byte 9
checks: .long 0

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
    jb    .L_start_low
    add   dword ptr [rip + checks], 1 # count how many comparisons we made
    cmp   eax, 13
    jae   .L_start_high

    mov   rsi, offset msg_zero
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
    mov   eax, 1
    mov   edi, 1
    syscall

    mov   eax, 60
    xor   edi, edi
    syscall
