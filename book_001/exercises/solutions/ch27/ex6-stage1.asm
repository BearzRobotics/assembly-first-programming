# stage1.asm: a boot sector that loads the SECOND sector of the disk to 0000:7E00 and jumps to it.
# The BIOS only ever loads one sector for us (512 bytes). To run more code, the first sector asks the BIOS for it:
# INT 13h, function 02h, "read sectors" (CHS addressing: cylinder, head, sector; sector numbers start at 1).
.code16
.intel_syntax noprefix
.include "real16.inc"

.set STAGE2, 0x7E00                 # right after the boot sector in memory (7C00h + 200h)

.text
.globl _start
_start:
    cli
    xor   ax, ax
    mov   ds, ax
    mov   es, ax
    mov   ss, ax
    mov   sp, 0x7C00
    sti
    cld
    mov   [boot_drive], dl          # the BIOS passes the drive number it booted from in dl: remember it
    mov   si, offset t_loading
    call16 print

    mov   ah, 0x02                  # function 02h: read sectors
    mov   al, 2                     # how many: sectors 2 AND 3 (they are adjacent on the disk, so one call loads both)
    mov   ch, 0                     # cylinder 0
    mov   cl, 2                     # sector 2 (sectors count from 1; sector 1 is this boot sector)
    mov   dh, 0                     # head 0
    mov   dl, [boot_drive]
    mov   bx, STAGE2                # es:bx = where to put the data
    int   0x13
    jc    .Lfailed                  # carry flag set = error; ah holds the error code
    mov   ax, STAGE2
    jmp   ax                        # run what we loaded (a jump through a register: llvm-mc has no "jmp constant" form)
.Lfailed:
    mov   si, offset t_failed
    call16 print
.Lhalt:
    hlt
    jmp   .Lhalt

print:
    push  bx
.Lprint_next:
    lodsb
    test  al, al
    jz    .Lprint_done
    mov   ah, 0x0E
    mov   bx, 0x0007
    int   0x10
    jmp   .Lprint_next
.Lprint_done:
    pop   bx
    ret16

boot_drive: .byte 0
t_loading:  .asciz "Stage 1: reading sector 2...\r\n"
t_failed:   .asciz "Disk read failed.\r\n"

.org 510
.word 0xAA55
