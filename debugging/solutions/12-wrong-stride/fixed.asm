; fixed.asm - the step between records is the record's size, character_size, from the struc.
; Build: make    Run: ./broken
default rel
global _start
%include "io.inc"
%include "character.inc"

section .data
defstr colon, ": level "
defstr nl,    10

; Three characters, one after another: an array of records.
party:
    istruc character
        at character.name_len, db 3
        at character.name,     db "Ana"
        at character.level,    db 1
    iend
    istruc character
        at character.name_len, db 2
        at character.name,     db "Bo"
        at character.level,    db 2
    iend
    istruc character
        at character.name_len, db 2
        at character.name,     db "Cy"
        at character.level,    db 3
    iend

section .text
_start:
    mov   r12, party                ; r12 = address of the current record
    mov   r13d, 3                   ; records left
.next:
    lea   rdi, [r12 + character.name_len]
    call  write_p
    say   colon
    movzx edi, byte [r12 + character.level]
    call  write_num
    say   nl
    add   r12, character_size       ; step to the next record: its size INCLUDING padding (52, not 49)
    dec   r13d
    jnz   .next
    mov   eax, 60
    xor   edi, edi
    syscall
