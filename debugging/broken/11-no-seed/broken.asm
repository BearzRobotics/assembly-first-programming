; broken.asm - roll 3d6 once and print the result. It never finishes. Find out why.
; Build: make    Run: timeout 2 ./broken ; echo $?    (124 means "killed by timeout")
default rel
global _start
%include "io.inc"
%include "random.inc"

section .data
defstr msg, "You rolled "
defstr nl,  10

section .text
_start:
    mov   edi, 3
    mov   esi, 6
    call  roll_dice
    mov   r12d, eax
    say   msg
    mov   edi, r12d
    call  write_num
    say   nl
    mov   eax, 60
    xor   edi, edi
    syscall
