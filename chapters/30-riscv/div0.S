# div0.S - Chapter 30: what RISC-V does when you divide by zero. (x86-64 raises an exception: Chapter 4's SIGFPE.)
# The ISA defines the result instead: the quotient of x / 0 is all ones (-1 for div), the remainder is x.
        .include "serial.inc"
        .globl  _start
        .section .text.start
_start:
        la      sp, __stack_top
        li      s0, 7
        li      s1, 0
        la      a0, m_div
        call    puts
        div     a0, s0, s1               # 7 / 0
        call    print_dec
        la      a0, m_rem
        call    puts
        rem     a0, s0, s1               # 7 % 0
        call    print_dec
        la      a0, m_min
        call    puts
        li      t0, -1
        slli    t1, t0, 63               # the most negative 64-bit number
        div     a0, t1, t0               # -2^63 / -1 would overflow: the result is defined as -2^63
        srli    a0, a0, 63               # print just its top bit: 1 means it stayed negative
        call    print_dec
        li      a0, 10
        call    put_char
        li      t0, FINISHER
        li      t1, 0x5555
        sw      t1, 0(t0)
1:      j       1b
        .section .rodata
m_div:  .asciz "7 / 0 = "
m_rem:  .asciz ", 7 % 0 = "
m_min:  .asciz ", top bit of (-2^63) / -1 = "
