; Challenge: party_total_level(rdi = address of the first record, esi = count) -> eax = sum of the levels.
; Records are character_size (52) bytes apart. A scale can only be 1, 2, 4 or 8, so the address of record i
; is computed with imul:  base + i * character_size.
default rel
global _start
%include "character.inc"

section .data
party:
    istruc character
        at character.level, db 1
    iend
    istruc character
        at character.level, db 2
    iend
    istruc character
        at character.level, db 3
    iend

section .text
party_total_level:
    xor   eax, eax                  ; total
    xor   ecx, ecx                  ; i
.next:
    cmp   ecx, esi
    jae   .done
    imul  rdx, rcx, character_size  ; rdx = i * 52
    movzx r8d, byte [rdi + rdx + character.level]
    add   eax, r8d
    inc   ecx
    jmp   .next
.done:
    ret

_start:
    mov   rdi, party
    mov   esi, 3
    call  party_total_level         ; 1 + 2 + 3
    mov   edi, eax
    mov   eax, 60
    syscall
