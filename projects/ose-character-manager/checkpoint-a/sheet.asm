# sheet.asm - OSE character manager, Checkpoint A: a fixed character sheet.
# All text is written out by hand; later chapters generate it from data.
# Character and numbers are original, invented for this book.
.intel_syntax noprefix

.globl _start

.data
sheet:  .ascii "=== Character Sheet ===\n"
       .ascii "Name:  Brannoc Thistledown\n"
       .ascii "Class: Fighter    Level: 1\n"
       .ascii "-----------------------\n"
       .ascii "STR 10   INT 12   WIS 14\n"
       .ascii "DEX  9   CON 15   CHA 11\n"
.equ sheet_len, . - sheet

.text
_start:
    mov eax, 1              # write
    mov edi, 1              # stdout
    mov rsi, offset sheet
    mov edx, offset sheet_len
    syscall

    mov eax, 60             # exit(0)
    xor edi, edi
    syscall
