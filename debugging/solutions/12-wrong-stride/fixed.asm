# fixed.asm - the step between records is the record's size, character_size, from the struc.
# Build: make    Run: ./broken
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "character.inc"

.data
defstr colon, ": level "
defstr nl, "\n"

# Three characters, one after another: an array of records.
party:
    1:
        .fill character.name_len - (. - 1b), 1, 0
        .byte 3
        .fill character.name - (. - 1b), 1, 0
        .ascii "Ana"
        .fill character.level - (. - 1b), 1, 0
        .byte 1
    .fill character_size - (. - 1b), 1, 0
    1:
        .fill character.name_len - (. - 1b), 1, 0
        .byte 2
        .fill character.name - (. - 1b), 1, 0
        .ascii "Bo"
        .fill character.level - (. - 1b), 1, 0
        .byte 2
    .fill character_size - (. - 1b), 1, 0
    1:
        .fill character.name_len - (. - 1b), 1, 0
        .byte 2
        .fill character.name - (. - 1b), 1, 0
        .ascii "Cy"
        .fill character.level - (. - 1b), 1, 0
        .byte 3
    .fill character_size - (. - 1b), 1, 0

.text
_start:
    mov   r12, offset party         # r12 = address of the current record
    mov   r13d, 3                   # records left
.L_start_next:
    lea   rdi, [r12 + character.name_len]
    call  write_p
    say   colon
    movzx edi, byte ptr [r12 + character.level]
    call  write_num
    say   nl
    add   r12, offset character_size # step to the next record: its size INCLUDING padding (52, not 49)
    dec   r13d
    jnz   .L_start_next
    mov   eax, 60
    xor   edi, edi
    syscall
