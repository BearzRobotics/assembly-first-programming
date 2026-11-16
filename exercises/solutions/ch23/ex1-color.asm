# ex1: yellow text on blue, written straight into the text screen. INT 10h AH=0Eh ignores BL in text modes (the cells keep the
# attribute 07h); to choose colors in text mode, write the cells yourself: each is a character byte and an attribute byte
# (attribute 1Eh = yellow on blue: background 1, foreground E).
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
    sti
    cld
    mov   ax, 0x0003                # clear the screen
    int   0x10
    mov   ax, 0xB800
    mov   es, ax                    # es:di -> the screen
    mov   di, 12 * 160              # row 12, column 0 (80 columns * 2 bytes = 160 per row)
    mov   si, offset message
.Lnext:
    lodsb
    test  al, al
    jz    .Lhalt
    mov   ah, 0x1E                  # attribute: yellow on blue
    stosw                           # [es:di] = ax (character, then attribute); di += 2
    jmp   .Lnext
.Lhalt:
    hlt
    jmp   .Lhalt
message: .asciz "Yellow on blue, no BIOS call"
.org 510
.word 0xAA55
