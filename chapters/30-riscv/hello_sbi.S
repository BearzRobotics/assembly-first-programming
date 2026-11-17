# hello_sbi.S - the same greeting, but asking the firmware (OpenSBI) to print: no UART code at all.
# QEMU's default firmware, OpenSBI, runs in machine mode and starts this in supervisor mode at 0x80200000
# with a0 = hart (CPU) number and a1 = address of the device tree.
        .globl  _start
        .section .text.start
_start:
        la      s0, message
1:      lbu     a0, 0(s0)
        beqz    a0, 2f
        li      a7, 1                    # SBI legacy extension 0x01: console putchar(a0)
        ecall
        addi    s0, s0, 1
        j       1b
2:      li      a7, 0x53525354           # SBI "SRST" extension: system reset
        li      a6, 0                    # function 0: system_reset
        li      a0, 0                    # type 0: shutdown
        li      a1, 0                    # reason 0: none
        ecall
3:      j       3b
        .section .rodata
message: .asciz "Hello from supervisor mode, by SBI!\n"
