# Exercise 3 (Chapter 30): read the clock, do some work, read it again, print the difference.
# Assemble with --defsym N=1000 (the default) or any other count of loop passes (try 2000000).
        .include "serial.inc"
        .ifndef N
        .set    N, 1000
        .endif
        .globl  _start
        .section .text.start
_start:
        la      sp, __stack_top
        li      t0, MTIME
        ld      s0, 0(t0)                # first reading
        li      t1, N
1:      addi    t1, t1, -1               # the work: N passes of a two-instruction loop
        bnez    t1, 1b
        ld      s1, 0(t0)                # second reading
        sub     s1, s1, s0
        la      a0, m_delta
        call    puts
        mv      a0, s1
        call    print_dec
        la      a0, m_ticks
        call    puts
        li      t0, FINISHER
        li      t1, 0x5555
        sw      t1, 0(t0)
2:      j       2b
        .section .rodata
m_delta: .asciz "delta = "
m_ticks: .asciz " ticks of 100 ns\n"
