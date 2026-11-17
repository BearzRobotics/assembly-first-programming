# Exercise 2 (Chapter 30): read a line, print it with the case of every letter flipped, repeat. The line "quit" powers off.
        .include "serial.inc"
        .equ    LINE_MAX, 80
        .globl  _start
        .section .text.start
_start:
        la      sp, __stack_top
main_loop:
        la      a0, line
        li      a1, LINE_MAX
        call    read_line                # (read_line echoes what is typed; the flipped copy follows)
        la      a0, line
        la      a1, w_quit
        call    match
        bnez    a0, quit
        la      s0, line
1:      lbu     a0, 0(s0)
        beqz    a0, 3f
        addi    t0, a0, -65              # 'A'
        li      t1, 25
        bleu    t0, t1, 2f               # an upper-case letter
        addi    t0, a0, -97              # 'a'
        bgtu    t0, t1, 4f               # not a lower-case letter either: print as it is
2:      xori    a0, a0, 0x20             # the two cases differ in exactly one bit
4:      call    put_char
        addi    s0, s0, 1
        j       1b
3:      li      a0, 10
        call    put_char
        j       main_loop
quit:
        li      t0, FINISHER
        li      t1, 0x5555
        sw      t1, 0(t0)
5:      j       5b
        .section .rodata
w_quit: .asciz "quit"
        .section .bss
line:   .skip   LINE_MAX
