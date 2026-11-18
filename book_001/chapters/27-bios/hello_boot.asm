# hello_boot.asm: the smallest useful boot sector. The BIOS loads these 512 bytes at 0000:7C00 and jumps there.
.code16
.intel_syntax noprefix

.text
.globl _start
_start:
    cli                             # no interrupts while the stack is being set up
    xor   ax, ax
    mov   ds, ax                    # segments: everything at segment 0, so an offset IS the address
    mov   es, ax
    mov   ss, ax
    mov   sp, 0x7C00                # the stack grows DOWN from the boot sector, away from our code
    sti
    mov   si, offset message
.Lnext:
    lodsb                           # al = [ds:si], si = si + 1
    test  al, al
    jz    .Lhalt
    mov   ah, 0x0E                  # BIOS teletype output: print al, advance the cursor
    mov   bx, 0x0007                # page 0, light grey
    int   0x10
    jmp   .Lnext
.Lhalt:
    hlt                             # wait for an interrupt ...
    jmp   .Lhalt                    # ... and wait again, forever

message: .asciz "Hello from a boot sector!\r\n"

.org 510                            # pad with zeros up to byte 510 ...
.word 0xAA55                        # ... and the signature the BIOS looks for (bytes 55 AA)
