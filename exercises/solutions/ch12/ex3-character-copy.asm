; Exercise 3: character_copy(rdi = destination record, rsi = source record) using rep movsb.
default rel
global _start
%include "io.inc"
%include "character.inc"

section .data
src:
    istruc character
        at character.name_len, db 4
        at character.name,     db "Hero"
        at character.level,    db 1
    iend
dst:
    times character_size db 0
defstr a, "source level: "
defstr b, "copy level:   "
defstr nl, 10

section .text
; character_copy(rdi = destination, rsi = source): copy one whole record
character_copy:
    mov   ecx, character_size       ; rep repeats movsb rcx times
    rep movsb                       ; copies a byte from [rsi] to [rdi], then rsi++, rdi++ (forward: DF is clear)
    ret

_start:
    mov   rdi, dst
    mov   rsi, src
    call  character_copy
    mov   byte [dst + character.level], 5     ; change the COPY only
    say   a
    movzx edi, byte [src + character.level]
    call  write_num
    say   nl
    say   b
    movzx edi, byte [dst + character.level]
    call  write_num
    say   nl
    lea   rdi, [dst + character.name_len]     ; the copy's name came along too
    call  write_p
    say   nl
    mov   eax, 60
    xor   edi, edi
    syscall
