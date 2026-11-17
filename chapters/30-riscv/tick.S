# tick.S - Chapter 30, optional: a timer interrupt. The machine's clock (CLINT mtime) counts at 10 MHz; when it reaches the
# value in mtimecmp the processor takes an interrupt: it stops what it was doing, saves the address in mepc, and jumps to the
# address in mtvec. The handler counts one tick and sets the next deadline 0.1 s later. The main program waits (wfi)
# and prints "tick 1", "tick 2", "tick 3" as the counter changes, then powers off.
        .include "serial.inc"
        .equ    MTIMECMP,   0x02004000   # CLINT: the deadline for hart 0
        .equ    INTERVAL,   1000000      # 1,000,000 ticks at 10 MHz = 0.1 s

        .globl  _start
        .section .text.start
_start:
        la      sp, __stack_top
        la      t0, trap
        csrw    mtvec, t0                # where interrupts and exceptions go
        la      t0, save
        csrw    mscratch, t0             # the handler's private scratch space (it cannot use the stack: see the text)
        li      t0, MTIME
        ld      t1, 0(t0)
        li      t2, INTERVAL
        add     t1, t1, t2
        li      t0, MTIMECMP
        sd      t1, 0(t0)                # first deadline: now + 0.1 s
        li      t0, 0x80
        csrs    mie, t0                  # MTIE (bit 7): this interrupt is allowed
        li      t0, 8
        csrs    mstatus, t0              # MIE (bit 3): interrupts are allowed at all
        li      s0, 0                    # s0 = the tick we have printed
1:      wfi                              # sleep until an interrupt
        la      t0, ticks
        ld      t1, 0(t0)
        beq     t1, s0, 1b               # nothing new
        mv      s0, t1
        la      a0, m_tick
        call    puts
        mv      a0, s0
        call    print_dec
        li      a0, 10
        call    put_char
        li      t0, 3
        blt     s0, t0, 1b
        li      t0, FINISHER
        li      t1, 0x5555
        sw      t1, 0(t0)
2:      j       2b

# The handler. It must leave every register as it found it, because the interrupted code does not know it ran. It
# borrows t0-t2: mscratch holds the address of a save area, and csrrw swaps a register with mscratch in one step.
        .balign 4
trap:
        csrrw   t0, mscratch, t0         # t0 = &save, mscratch = the interrupted t0
        sd      t1, 0(t0)
        sd      t2, 8(t0)
        csrr    t1, mcause
        bgez    t1, 9f                   # top bit clear: an exception, not an interrupt: we do not expect one
        li      t2, MTIME
        ld      t1, 0(t2)
        li      t2, INTERVAL
        add     t1, t1, t2
        li      t2, MTIMECMP
        sd      t1, 0(t2)                # next deadline (this also clears the pending interrupt)
        la      t2, ticks
        ld      t1, 0(t2)
        addi    t1, t1, 1
        sd      t1, 0(t2)
        ld      t1, 0(t0)
        ld      t2, 8(t0)
        csrrw   t0, mscratch, t0         # t0 = the interrupted t0 again, mscratch = &save again
        mret
9:      li      t1, 0x13333              # report failure to QEMU (exit status 1) and stop
        li      t0, FINISHER
        sw      t1, 0(t0)
        j       9b

        .section .rodata
m_tick:     .asciz "tick "
        .section .bss
        .balign 8
ticks:      .skip 8
save:       .skip 16
