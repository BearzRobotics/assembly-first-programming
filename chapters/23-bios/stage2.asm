# stage2.asm: the second sector. It is not a boot sector (no signature); stage1 loaded it at 7E00h and jumped here.
# It is assembled for that address:  ld -Ttext=0x7E00
.code16
.intel_syntax noprefix

.text
.globl _start
_start:
    mov   si, offset t_hello
.Lnext:
    lodsb
    test  al, al
    jz    .Lhalt
    mov   ah, 0x0E
    mov   bx, 0x0007
    int   0x10
    jmp   .Lnext
.Lhalt:
    hlt
    jmp   .Lhalt

t_hello: .asciz "Stage 2: running from sector 2, at address 7E00h.\r\n"

.org 512                            # a whole sector, so the disk image is exactly two sectors
