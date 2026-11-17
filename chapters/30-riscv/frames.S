# frames.S - Chapter 30: the RISC-V calling convention in two functions.
#   square(a0)       a leaf function: calls nobody, so it needs no stack frame and does not touch ra
#   fact(a0)         recursive: it must save ra (the call overwrites it) and s0 (it keeps n across the call)
# Prints   square(12) = 144   and   fact(10) = 3628800
        .include "serial.inc"
        .globl  _start
        .section .text.start
_start:
        la      sp, __stack_top
        la      a0, m_square
        call    puts
        li      a0, 12
        call    square
        call    print_dec
        li      a0, 10
        call    put_char
        la      a0, m_fact
        call    puts
        li      a0, 10
        call    fact
        call    print_dec
        li      a0, 10
        call    put_char
        li      t0, FINISHER
        li      t1, 0x5555
        sw      t1, 0(t0)
1:      j       1b

# square(a0 = n) -> a0 = n * n
square:
        mul     a0, a0, a0
        ret

# fact(a0 = n) -> a0 = n!   (n = 0 and 1 give 1)
fact:
        addi    sp, sp, -16              # a 16-byte frame: the stack pointer stays 16-byte aligned
        sd      ra, 8(sp)                # where we return to
        sd      s0, 0(sp)                # s0 is callee-saved: we promise to give it back unchanged
        mv      s0, a0                   # keep n across the recursive call
        li      t0, 1
        ble     a0, t0, 1f
        addi    a0, a0, -1
        call    fact                     # a0 = (n-1)!
        mul     a0, a0, s0               # n * (n-1)!
        j       2f
1:      li      a0, 1
2:      ld      ra, 8(sp)
        ld      s0, 0(sp)
        addi    sp, sp, 16
        ret

        .section .rodata
m_square:   .asciz "square(12) = "
m_fact:     .asciz "fact(10) = "
