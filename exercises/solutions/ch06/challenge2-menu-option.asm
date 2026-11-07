# menu.asm - OSE character manager, Chapter 6: the main loop.
# Shows a menu, reads a line, acts on its first character, repeats until 'q' or end of input.
# Input is read ONE BYTE at a time so that it behaves the same from a keyboard or a pipe.
# Build: make    Run: ./menu
# Try also: printf '1\n2\nx\nq\n' | ./menu
.intel_syntax noprefix

.globl _start

# print buffer, length  -- an assembler macro: the assembler pastes these
# instructions wherever it is used. It is NOT a function (see Chapter 9).
.macro print buf, len
    mov   eax, 1
    mov   edi, 1
    mov   rsi, offset \buf
    mov   edx, offset \len
    syscall
.endm

# read1 -- read one byte from standard input into buf; rax = 1, 0 (end of input), or negative (error)
.macro read1
    xor   eax, eax              # read(0, buf, 1): system call number 0
    xor   edi, edi              # file descriptor 0 = standard input
    mov   rsi, offset buf
    mov   edx, 1
    syscall
.endm

.data
menu:   .byte 10
        .ascii "1) Show character sheet\n"
         .ascii "2) Show STR modifier\n"
         .ascii "3) Show total of scores\n"
         .ascii "q) Quit\n"
         .ascii "> "
.equ menu_len, . - menu
sheet:  .ascii "=== Character Sheet ===\n"
         .ascii "Name:  Brannoc Thistledown\n"
         .ascii "Class: Fighter    Level: 1\n"
         .ascii "STR 10   INT 12   WIS 14\n"
         .ascii "DEX  9   CON 15   CHA 11\n"
.equ sheet_len, . - sheet
modmsg: .ascii "STR 10: modifier 0\n"
.equ modmsg_len, . - modmsg
totmsg: .ascii "Total of scores: 71\n"
.equ totmsg_len, . - totmsg
bad:    .ascii "Unknown choice.\n"
.equ bad_len, . - bad
bye:    .ascii "Goodbye.\n"
.equ bye_len, . - bye

.bss
buf:    .skip 1                 # one zeroed byte for typed input

.text
_start:
.L_start_main_loop:
    print menu, menu_len

    read1
    cmp   rax, 0
    jle   .L_start_quit         # end of input or error: stop
    movzx ebx, byte ptr [rip + buf] # ebx = the first character: the choice
# (syscall preserves rbx; it clobbers rax, rcx, r11)

    cmp   bl, 10                # an empty line? nothing to discard
    je    .L_start_dispatch
.L_start_discard:               # inner loop: throw away the rest of the line
    read1
    cmp   rax, 0
    jle   .L_start_dispatch     # input ended mid-line: act on what we have
    cmp   byte ptr [rip + buf], 10 # newline ends the line
    jne   .L_start_discard

.L_start_dispatch:
    cmp   bl, '1'
    je    .L_start_show_sheet
    cmp   bl, '2'
    je    .L_start_show_mod
    cmp   bl, '3'
    je    .L_start_show_total
    cmp   bl, 'q'
    je    .L_start_quit
    cmp   bl, 'Q'
    je    .L_start_quit
    print bad, bad_len
    jmp   .L_start_main_loop

.L_start_show_sheet:
    print sheet, sheet_len
    jmp   .L_start_main_loop
.L_start_show_mod:
    print modmsg, modmsg_len
    jmp   .L_start_main_loop

.L_start_show_total:
    print totmsg, totmsg_len
    jmp   .L_start_main_loop

.L_start_quit:
    print bye, bye_len
    mov   eax, 60
    xor   edi, edi
    syscall
