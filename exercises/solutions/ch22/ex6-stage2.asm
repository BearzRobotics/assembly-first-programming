# ex6: two sectors loaded by ex6-stage1: sector 2 at 7E00h and sector 3 at 8000h. Linked with -Ttext=0x7E00.
.code16
.intel_syntax noprefix
.include "real16.inc"
.text
.globl _start
_start:
    mov   si, offset t_two
    call16 print_z
    jmp   sector3                   # sector 2 ends at 7FFFh; the code of sector 3 starts at 8000h, which is after .org 512
print_z:
    lodsb
    test  al, al
    jz    1f
    mov   ah, 0x0E
    mov   bx, 0x0007
    int   0x10
    jmp   print_z
1:  ret16
t_two: .asciz "Sector 2 at 7E00h.\r\n"
.org 512                            # a whole sector: whatever follows is the THIRD sector
sector3:
    mov   si, offset t_three
    call16 print_z
.Lhalt:
    hlt
    jmp   .Lhalt
t_three: .asciz "Sector 3 at 8000h.\r\n"
.org 1024
