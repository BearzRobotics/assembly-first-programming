; menu.asm - OSE character manager, Chapter 6: the main loop.
; Shows a menu, reads a line, acts on its first character, repeats until 'q' or end of input.
; Input is read ONE BYTE at a time so that it behaves the same from a keyboard or a pipe.
; Build: make    Run: ./menu
; Try also: printf '1\n2\nx\nq\n' | ./menu
default rel
global _start

; print buffer, length  -- an assembler macro: the assembler pastes these
; instructions wherever it is used. It is NOT a function (see Chapter 9).
%macro print 2
    mov   eax, 1
    mov   edi, 1
    mov   rsi, %1
    mov   edx, %2
    syscall
%endmacro

; read1 -- read one byte from standard input into buf; rax = 1, 0 (end of input), or negative (error)
%macro read1 0
    xor   eax, eax              ; read(0, buf, 1): system call number 0
    xor   edi, edi              ; file descriptor 0 = standard input
    mov   rsi, buf
    mov   edx, 1
    syscall
%endmacro

section .data
menu:    db 10, "1) Show character sheet", 10
         db "2) Show STR modifier", 10
         db "3) Show total of scores", 10
         db "q) Quit", 10
         db "> "
menu_len: equ $ - menu
sheet:   db "=== Character Sheet ===", 10
         db "Name:  Brannoc Thistledown", 10
         db "Class: Fighter    Level: 1", 10
         db "STR 10   INT 12   WIS 14", 10
         db "DEX  9   CON 15   CHA 11", 10
sheet_len: equ $ - sheet
modmsg:  db "STR 10: modifier 0", 10
modmsg_len: equ $ - modmsg
totmsg:  db "Total of scores: 71", 10
totmsg_len: equ $ - totmsg
bad:     db "Unknown choice.", 10
bad_len: equ $ - bad
bye:     db "Goodbye.", 10
bye_len: equ $ - bye

section .bss
buf: resb 1                     ; one zeroed byte for typed input

section .text
_start:
.main_loop:
    print menu, menu_len

    read1
    cmp   rax, 0
    jle   .quit                 ; end of input or error: stop
    movzx ebx, byte [buf]       ; ebx = the first character: the choice
                                ; (syscall preserves rbx; it clobbers rax, rcx, r11)

    cmp   bl, 10                ; an empty line? nothing to discard
    je    .dispatch
.discard:                       ; inner loop: throw away the rest of the line
    read1
    cmp   rax, 0
    jle   .dispatch             ; input ended mid-line: act on what we have
    cmp   byte [buf], 10        ; newline ends the line
    jne   .discard

.dispatch:
    cmp   bl, '1'
    je    .show_sheet
    cmp   bl, '2'
    je    .show_mod
    cmp   bl, '3'
    je    .show_total
    cmp   bl, 'q'
    je    .quit
    cmp   bl, 'Q'
    je    .quit
    print bad, bad_len
    jmp   .main_loop

.show_sheet:
    print sheet, sheet_len
    jmp   .main_loop
.show_mod:
    print modmsg, modmsg_len
    jmp   .main_loop

.show_total:
    print totmsg, totmsg_len
    jmp   .main_loop

.quit:
    print bye, bye_len
    mov   eax, 60
    xor   edi, edi
    syscall
