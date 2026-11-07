# Challenge: party_total_level(rdi = address of the first record, esi = count) -> eax = sum of the levels.
# Records are character_size (52) bytes apart. A scale can only be 1, 2, 4 or 8, so the address of record i
# is computed with imul:  base + i * character_size.
.intel_syntax noprefix

.globl _start
.include "character.inc"

.data
party:
    1:
        .fill character.level - (. - 1b), 1, 0
        .byte 1
    .fill character_size - (. - 1b), 1, 0
    1:
        .fill character.level - (. - 1b), 1, 0
        .byte 2
    .fill character_size - (. - 1b), 1, 0
    1:
        .fill character.level - (. - 1b), 1, 0
        .byte 3
    .fill character_size - (. - 1b), 1, 0

.text
party_total_level:
    xor   eax, eax                  # total
    xor   ecx, ecx                  # i
.Lparty_total_level_next:
    cmp   ecx, esi
    jae   .Lparty_total_level_done
    imul  rdx, rcx, offset character_size # rdx = i * 52
    movzx r8d, byte ptr [rdi + rdx + character.level]
    add   eax, r8d
    inc   ecx
    jmp   .Lparty_total_level_next
.Lparty_total_level_done:
    ret

_start:
    mov   rdi, offset party
    mov   esi, 3
    call  party_total_level         # 1 + 2 + 3
    mov   edi, eax
    mov   eax, 60
    syscall
