; fixed.asm - the name is read with read_line, which never stores more than the capacity.
; A long name is cut to 8 characters, and the LEVEL stays 1.
; Build: make    Run: ./broken        Try: printf 'Mira\n' | ./broken   and   printf 'Bartholomew\n' | ./broken
default rel
global _start
%include "io.inc"

section .data
defstr ask,    "Name: "
defstr lvl,    "Level: "
defstr nl,     10
name:  times 8 db 0                 ; room for 8 characters
level: db 1                         ; the variable stored right after the name

section .text
_start:
    say   ask

    mov   rdi, name                 ; read_line(name, 8): stores at most 8 bytes and discards the rest of the line
    mov   esi, 8
    call  read_line

    say   lvl
    movzx edi, byte [level]
    call  write_num
    say   nl

    mov   eax, 60
    xor   edi, edi
    syscall
