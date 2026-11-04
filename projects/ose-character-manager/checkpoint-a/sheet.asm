; sheet.asm - OSE character manager, Checkpoint A: a fixed character sheet.
; All text is written out by hand; later chapters generate it from data.
; Character and numbers are original, invented for this book.
default rel
global _start

section .data
sheet: db "=== Character Sheet ===", 10
       db "Name:  Brannoc Thistledown", 10
       db "Class: Fighter    Level: 1", 10
       db "-----------------------", 10
       db "STR 10   INT 12   WIS 14", 10
       db "DEX  9   CON 15   CHA 11", 10
sheet_len: equ $ - sheet

section .text
_start:
    mov eax, 1              ; write
    mov edi, 1              ; stdout
    mov rsi, sheet
    mov edx, sheet_len
    syscall

    mov eax, 60             ; exit(0)
    xor edi, edi
    syscall
