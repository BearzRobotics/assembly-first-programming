# hello.S - Chapter 30: the smallest program for QEMU's RISC-V "virt" machine. No operating system, no firmware.
# Prints a line on the first serial port (an NS16550 UART at 0x10000000), then powers the machine off.
        .globl  _start
        .section .text.start
_start:
        la      sp, __stack_top          # nobody gave us a stack
        la      a0, message
        call    puts
        li      t0, 0x100000             # the "test finisher" device: writing 0x5555 powers the machine off
        li      t1, 0x5555
        sw      t1, 0(t0)
1:      j       1b                       # (never reached under QEMU)

# puts(a0 = address of a zero-terminated string)
puts:
        li      t0, 0x10000000           # UART base
1:      lbu     t1, 0(a0)
        beqz    t1, 3f
2:      lbu     t2, 5(t0)                # line status register
        andi    t2, t2, 0x20             # THRE: transmitter holding register empty
        beqz    t2, 2b
        sb      t1, 0(t0)
        addi    a0, a0, 1
        j       1b
3:      ret

        .section .rodata
message: .asciz "Hello from RISC-V!\n"
