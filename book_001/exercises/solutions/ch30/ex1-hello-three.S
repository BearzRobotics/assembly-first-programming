# Exercise 1 (Chapter 30): the greeting three times, with a loop. s0 is the counter: it is callee-saved, so puts keeps it.
        .include "serial.inc"
        .globl  _start
        .section .text.start
_start:
        la      sp, __stack_top
        li      s0, 3
1:      la      a0, message
        call    puts
        addi    s0, s0, -1
        bnez    s0, 1b
        li      t0, FINISHER
        li      t1, 0x5555
        sw      t1, 0(t0)
2:      j       2b
        .section .rodata
message: .asciz "Hello again from RISC-V!\n"
