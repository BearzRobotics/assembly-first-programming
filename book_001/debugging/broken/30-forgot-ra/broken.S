# broken.S - Chapter 30's broken program. It should print three lines and power the machine off:
#     Hello
#     World
#     Done.
# It prints the first two and then does nothing, forever. Nothing crashes and nothing is printed about it.
# Find out why without changing the program until you can explain what the processor is doing.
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
        la      a0, m_hello
        call    puts
        la      a0, m_world
        call    puts
        ret

        .section .rodata
m_hello: .asciz "Hello\n"
m_world: .asciz "World\n"
m_done:  .asciz "Done.\n"
