# boot.s: a boot sector that proves the QEMU part of the workshop works. It prints one line to the serial port
# and tells QEMU to exit with a chosen status through the isa-debug-exit device. Assembly is required here:
# a BIOS boot sector runs in 16-bit real mode, which Zig does not produce. (Book 1, Chapter 27 explains boot sectors.)
.code16
.intel_syntax noprefix

.text
.globl _start
_start:
    cli
    xor   ax, ax
    mov   ds, ax                    # offset == address in segment 0
    mov   si, offset message
    mov   dx, 0x3F8                 # COM1: writing a byte to this port sends it out of QEMU's serial line
.Lnext:
    lodsb
    test  al, al
    jz    .Ldone
    out   dx, al
    jmp   .Lnext
.Ldone:
    mov   dx, 0xF4                  # the isa-debug-exit device (iobase=0xf4 on QEMU's command line)
    mov   al, EXIT_VALUE            # QEMU exits with status (value << 1) | 1: 0x10 gives 33
    out   dx, al
.Lhang:
    hlt
    jmp   .Lhang

message: .asciz "workshop ok\r\n"

.org 510
.word 0xAA55
