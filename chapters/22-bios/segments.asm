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

    mov   si, offset t_alias
    call16 print

    # Two names for one byte. 0050h * 16 = 500h, so 0050:0000 and 0000:0500 are the same physical address.
    mov   ax, 0x0050
    mov   es, ax
    mov   byte ptr es:[0x0000], 'Z' # write through the name 0050:0000 ...
    xor   ax, ax
    mov   es, ax
    mov   al, es:[0x0500]           # ... read through the name 0000:0500
    call16 put_char
    mov   si, offset t_crlf
    call16 print

    # The arithmetic, done by the program and printed in hex.
    mov   si, offset t_calc
    call16 print
    mov   ax, 0xB800                # segment
    mov   di, ax
    shl   di, 4                     # low 16 bits of segment * 16 (kept in di: print_hex16 changes cx)
    mov   dx, ax
    shr   dx, 12                    # the top 4 bits of the segment: the part that does not fit in 16 bits
    mov   ax, dx
    call16 print_hex16               # prints 000B
    mov   ax, di
    call16 print_hex16               # prints 8000: together B8000
    mov   si, offset t_crlf
    call16 print

    # A 32-bit register in real mode: allowed, using the 66h prefix the assembler adds for you.
    mov   si, offset t_eax
    call16 print
    mov   eax, 0x12345678
    shr   eax, 16                   # the high half, which ax cannot name
    call16 print_hex16               # prints 1234
    mov   si, offset t_crlf
    call16 print

    # Write straight into the screen: segment B800h is the text screen. Row 0, column 79 is offset 79 * 2.
    mov   ax, 0xB800
    mov   es, ax
    mov   word ptr es:[79 * 2], 0x1F41   # character 'A' (41h) with attribute 1Fh (white on blue)
    mov   si, offset t_done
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

t_alias: .asciz "0050:0000 and 0000:0500 are one byte. Written Z, read: "
t_calc:  .asciz "B800h * 16 = 0x"
t_eax:   .asciz "eax = 12345678h; the high half: 0x"
t_done:  .asciz "The A at the top right was written to B800:009E.\r\n"
t_crlf:  .asciz "\r\n"

.org 510
.word 0xAA55
