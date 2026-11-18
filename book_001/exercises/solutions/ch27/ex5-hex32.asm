# segments.asm: what "segment:offset" means, shown with the machine instead of described.
# A real-mode address is TWO 16-bit numbers. The processor forms the 20-bit physical address as  segment * 16 + offset.
# So the same physical byte has many names, and the screen (physical B8000h) is reachable as segment B800h, offset 0.
.code16
.intel_syntax noprefix
.include "real16.inc"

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
    mov   ax, 0x0003                # clear the screen
    int   0x10

    mov   si, offset t_val
    call16 print
    mov   eax, 0xDEADBEEF           # a 32-bit value: the assembler adds the 66h operand-size prefix
    push  eax                       # save all 32 bits (pushes 4 bytes)
    shr   eax, 16                   # ax = the high half, DEAD
    call16 print_hex16
    pop   eax
    call16 print_hex16               # ax = the low half, BEEF (the high half of eax is ignored)
    mov   si, offset t_crlf
    call16 print
.Lhalt:
    hlt
    jmp   .Lhalt
# print(si = zero-terminated string)   Changes: ax, si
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

# put_char(al = character)   Changes: ax
put_char:
    push  bx
    mov   ah, 0x0E
    mov   bx, 0x0007
    int   0x10
    pop   bx
    ret16

# print_hex16(ax = number): four hex digits.   Changes: ax, cx
print_hex16:
    mov   cx, 4
.Lhex_next:
    rol   ax, 4                     # bring the top nibble to the bottom
    push  ax
    and   al, 0x0F
    add   al, '0'
    cmp   al, '9'
    jbe   .Lhex_print
    add   al, 'A' - '9' - 1         # 10..15 -> 'A'..'F'
.Lhex_print:
    call16 put_char
    pop   ax
    dec   cx
    jnz   .Lhex_next
    ret16

t_val:   .asciz "0x"
t_crlf:  .asciz "\r\n"

.org 510
.word 0xAA55
