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

    mov   byte ptr [0x0500], 'Q'    # write through the name 0000:0500 (ds = 0)
    mov   si, offset t_names
    call16 print
    mov   bx, offset table
    mov   cx, 5
.Lnext:
    mov   ax, [bx]                  # segment
    mov   es, ax
    mov   di, [bx + 2]              # offset
    mov   al, es:[di]
    cmp   al, 'Q'
    mov   al, '.'                   # not an alias: some other byte of memory
    jne   .Lshow
    mov   al, 'Q'                   # an alias of 0000:0500
.Lshow:
    call16 put_char
    add   bx, 4
    dec   cx
    jnz   .Lnext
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

table:
    .word 0x0040, 0x0100            # 0040:0100  -> 0x400 + 0x100 = 0x00500
    .word 0x0050, 0x0000            # 0050:0000  -> 0x500
    .word 0x0001, 0x04F0            # 0001:04F0  -> 0x10 + 0x4F0 = 0x500
    .word 0x0000, 0x0500            # 0000:0500
    .word 0x0100, 0xF500            # 0100:F500  -> 0x1000 + 0xF500 = 0x10500: NOT the same byte
t_names: .asciz "aliases of 0000:0500 (Q = same byte): "

.org 510
.word 0xAA55
