# Exercise 4 (Chapter 30): the sum of the bytes of a string, and that sum reduced to one byte (the simplest checksum).
        .include "serial.inc"
        .globl  _start
        .section .text.start
_start:
        la      sp, __stack_top
        la      t0, text
        li      s0, 0
1:      lbu     t1, 0(t0)
        beqz    t1, 2f
        add     s0, s0, t1
        addi    t0, t0, 1
        j       1b
2:      la      a0, m_sum
        call    puts
        mv      a0, s0
        call    print_dec
        la      a0, m_byte
        call    puts
        andi    a0, s0, 255              # the sum modulo 256
        call    print_dec
        li      a0, 10
        call    put_char
        li      t0, FINISHER
        li      t1, 0x5555
        sw      t1, 0(t0)
3:      j       3b
        .section .rodata
text:   .asciz "Hello"
m_sum:  .asciz "sum = "
m_byte: .asciz ", as one byte = "
