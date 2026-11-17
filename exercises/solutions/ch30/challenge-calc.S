# Independent challenge (Chapter 30): a calculator over the serial port.  A line is   NUMBER OPERATOR NUMBER   with the operator
# one of  +  -  *  /  %  and the numbers signed decimal integers.  It prints the result; "Divide by zero." for / or % by 0
# (RISC-V would quietly give -1 or the dividend: the program must say so); "Bad input." for anything else; "quit" powers off.
        .include "serial.inc"
        .equ    LINE_MAX, 80
        .globl  _start
        .section .text.start
_start:
        la      sp, __stack_top
main_loop:
        la      sp, __stack_top
        la      a0, prompt
        call    puts
        la      a0, line
        li      a1, LINE_MAX
        call    read_line
        la      a0, line
        la      a1, w_quit
        call    match
        bnez    a0, quit
        la      a0, line
        call    skip_spaces
        call    parse_num                # first number
        bnez    a2, bad
        mv      s0, a0
        mv      a0, a1
        call    skip_spaces
        lbu     s2, 0(a0)                # the operator
        lbu     t0, 1(a0)
        li      t1, 32
        bne     t0, t1, bad              # exactly one character, then a space
        addi    a0, a0, 1
        call    skip_spaces
        call    parse_num                # second number
        bnez    a2, bad
        lbu     t0, 0(a1)
        bnez    t0, bad                  # nothing may follow it
        mv      s1, a0
        li      t0, 43                   # '+'
        beq     s2, t0, do_add
        li      t0, 45                   # '-'
        beq     s2, t0, do_sub
        li      t0, 42                   # '*'
        beq     s2, t0, do_mul
        li      t0, 47                   # '/'
        beq     s2, t0, do_div
        li      t0, 37                   # '%'
        beq     s2, t0, do_rem
bad:    la      a0, m_bad
        call    puts
        j       main_loop
do_add: add     a0, s0, s1
        j       show
do_sub: sub     a0, s0, s1
        j       show
do_mul: mul     a0, s0, s1
        j       show
do_div: beqz    s1, divzero
        div     a0, s0, s1
        j       show
do_rem: beqz    s1, divzero
        rem     a0, s0, s1
show:   call    print_dec
        li      a0, 10
        call    put_char
        j       main_loop
divzero:
        la      a0, m_div0
        call    puts
        j       main_loop
quit:
        li      t0, FINISHER
        li      t1, 0x5555
        sw      t1, 0(t0)
1:      j       1b

# skip_spaces(a0 = text) -> a0 = text without leading spaces
skip_spaces:
1:      lbu     t0, 0(a0)
        li      t1, 32
        bne     t0, t1, 2f
        addi    a0, a0, 1
        j       1b
2:      ret

# parse_num(a0 = text) -> a0 = value, a1 = text after the number, a2 = 0 if there was a number (optional '-', 1 to 18 digits)
# that ends at a space or the end of the text, else 1
parse_num:
        li      a2, 0                    # (reused below as the status)
        li      a3, 0                    # sign: 1 if negative
        li      a4, 0                    # value
        li      a5, 0                    # digits
        lbu     t0, 0(a0)
        li      t1, 45
        bne     t0, t1, 1f
        li      a3, 1
        addi    a0, a0, 1
1:      lbu     t0, 0(a0)
        addi    t1, t0, -48
        li      t2, 9
        bgtu    t1, t2, 2f
        li      t3, 10
        mul     a4, a4, t3
        add     a4, a4, t1
        addi    a5, a5, 1
        addi    a0, a0, 1
        j       1b
2:      beqz    a5, 9f                   # no digits
        li      t2, 18
        bgt     a5, t2, 9f
        beqz    t0, 3f                   # ended at the end of the text ...
        li      t1, 32
        bne     t0, t1, 9f               # ... or at a space: anything else is an error
3:      beqz    a3, 4f
        neg     a4, a4
4:      mv      a1, a0
        mv      a0, a4
        li      a2, 0
        ret
9:      li      a0, 0
        mv      a1, a0
        li      a2, 1
        ret

        .section .rodata
prompt: .asciz "calc> "
w_quit: .asciz "quit"
m_bad:  .asciz "Bad input.\n"
m_div0: .asciz "Divide by zero.\n"
        .section .bss
line:   .skip   LINE_MAX
