# average.asm: print a character's name and the average of their ability scores.
# Expected:   Mira: 6 scores
#             average ability score: 12.50
.intel_syntax noprefix

.section .rodata
fmt_count: .asciz "%s: %d scores\n"
fmt_avg:   .asciz "average ability score: %.2f\n"
name:      .asciz "Mira"
avg:       .double 12.5

.text
.globl main
main:
    sub   rsp, 8                    # FIX: on entry rsp is 8 below a multiple of 16; this restores the alignment before each call
    lea   rdi, [rip + fmt_count]
    lea   rsi, [rip + name]
    mov   edx, 6
    xor   eax, eax
    call  printf@PLT

    lea   rdi, [rip + fmt_avg]
    movsd xmm0, [rip + avg]
    mov   eax, 1                    # one floating-point argument, in xmm0
    call  printf@PLT

    xor   eax, eax
    add   rsp, 8
    ret
