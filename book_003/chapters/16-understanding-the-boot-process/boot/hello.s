# hello.s: the smallest boot sector that proves it ran. The BIOS loads this sector to 0000:7C00 and jumps there in real mode.
# It writes a line to the first serial port (COM1, I/O port 0x3F8: QEMU shows it on our terminal) and then asks QEMU to exit
# through the isa-debug-exit device (port 0xF4). The same two ports are used in Chapters 17 and 18.
.code16
.intel_syntax noprefix

.text
.globl _start
_start:
    cli
    xor   ax, ax
    mov   ds, ax
    mov   ss, ax
    mov   sp, 0x7C00
    mov   si, offset message
.Lnext:
    lodsb
    test  al, al
    jz    .Ldone
    mov   dx, 0x3F8
    out   dx, al
    jmp   .Lnext
.Ldone:
    mov   dx, 0xF4
    mov   al, 0x10                  # QEMU exits with status (0x10 << 1) | 1 = 33
    out   dx, al
.Lhang:
    hlt
    jmp   .Lhang

message: .asciz "hello from the boot sector\r\n"

.org 510
.word 0xAA55
