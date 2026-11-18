# fixed.S - the solution to 30-forgot-ra: greet saves ra before it calls anything, and gives it back before it returns.
        .include "serial.inc"
        .globl  _start
        .section .text.start
_start:
        la      sp, __stack_top
        call    greet
        la      a0, m_done
        call    puts
        li      t0, FINISHER
        li      t1, 0x5555
        sw      t1, 0(t0)
1:      j       1b

# greet(): print two lines
greet:
        addi    sp, sp, -16              # a frame of 16 bytes keeps sp aligned
        sd      ra, 8(sp)                # the call below overwrites ra: keep our own return address
        la      a0, m_hello
        call    puts
        la      a0, m_world
        call    puts
        ld      ra, 8(sp)
        addi    sp, sp, 16
        ret

        .section .rodata
m_hello: .asciz "Hello\n"
m_world: .asciz "World\n"
m_done:  .asciz "Done.\n"
