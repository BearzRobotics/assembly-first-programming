# Independent challenge: a boot sector that adds the three bytes after `data`, prints the sum as one digit on the serial port,
# and exits with the status (sum << 1) | 1. For data = 1, 2, 3 the sum is 6: it prints "6" and QEMU's status is 13.
.code16
.intel_syntax noprefix
.text
.globl _start
_start:
    cli
    xor   ax, ax
    mov   ds, ax
    mov   si, offset data
    xor   bl, bl                    # bl = running sum
    mov   cx, 3
.Ladd:
    lodsb
    add   bl, al
    loop  .Ladd
    mov   dx, 0x3F8
    mov   al, bl
    add   al, '0'                   # one digit is enough while the sum is below 10
    out   dx, al
    mov   al, '\r'
    out   dx, al
    mov   al, '\n'
    out   dx, al
    mov   dx, 0xF4
    mov   al, bl                    # the exit status will be (sum << 1) | 1
    out   dx, al
.Lhang:
    hlt
    jmp   .Lhang
data: .byte 1, 2, 3
.org 510
.word 0xAA55
