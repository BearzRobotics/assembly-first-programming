# Exercise 3: character_copy(rdi = destination record, rsi = source record) using rep movsb.
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "character.inc"

.data
src:
    1:
        .fill character.name_len - (. - 1b), 1, 0
        .byte 4
        .fill character.name - (. - 1b), 1, 0
        .ascii "Hero"
        .fill character.level - (. - 1b), 1, 0
        .byte 1
    .fill character_size - (. - 1b), 1, 0
dst:
    .fill character_size, 1, 0
defstr a, "source level: "
defstr b, "copy level:   "
defstr nl, "\n"

.text
# character_copy(rdi = destination, rsi = source): copy one whole record
character_copy:
    mov   ecx, offset character_size # rep repeats movsb rcx times
    rep movsb                       # copies a byte from [rsi] to [rdi], then rsi++, rdi++ (forward: DF is clear)
    ret

_start:
    mov   rdi, offset dst
    mov   rsi, offset src
    call  character_copy
    mov   byte ptr [rip + dst + character.level], 5 # change the COPY only
    say   a
    movzx edi, byte ptr [rip + src + character.level]
    call  write_num
    say   nl
    say   b
    movzx edi, byte ptr [rip + dst + character.level]
    call  write_num
    say   nl
    lea   rdi, [rip + dst + character.name_len] # the copy's name came along too
    call  write_p
    say   nl
    mov   eax, 60
    xor   edi, edi
    syscall
