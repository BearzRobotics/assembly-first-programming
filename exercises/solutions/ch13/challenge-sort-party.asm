; Challenge: sort the party BY LEVEL, lowest first, keeping characters with equal levels in their original order
; (a STABLE sort). Insertion sort again, but the elements are 52-byte records, so "move" means copy a whole
; record, and the key needs a place to wait: a spare record, `key`.
default rel
global _start
%include "io.inc"
%include "character.inc"

section .data
defstr open,  " (level "
defstr close, ")", 10
%macro newchar 2
    %strlen %%len %1
    istruc character
        at character.name_len, db %%len
        at character.name,     db %1
        at character.level,    db %2
    iend
%endmacro
party:
    newchar "Zenobar the Grey", 3
    newchar "Pip Underbough", 1
    newchar "Isolde Verrane", 2
    newchar "Brannoc Thistledown", 1
PARTY_COUNT equ 4

section .bss
key: resb character_size

section .text
; copy_record(rdi = destination, rsi = source)
copy_record:
    mov   ecx, character_size
    cld
    rep movsb
    ret

; sort_party(rdi = first record, esi = count)
sort_party:
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    mov   r12, rdi
    mov   r13d, esi
    mov   ebx, 1                    ; i: records 0 .. i-1 are already in order
.outer:
    cmp   ebx, r13d
    jae   .done
    imul  eax, ebx, character_size
    lea   rsi, [r12 + rax]
    mov   rdi, key
    call  copy_record               ; key = record i
    mov   r14d, ebx                 ; j = where the key would go
.inner:
    test  r14d, r14d
    jz    .place
    imul  eax, r14d, character_size
    lea   r15, [r12 + rax]          ; &record j
    mov   cl, [r15 - character_size + character.level]     ; the level of record j-1
    cmp   cl, [key + character.level]
    jbe   .place                    ; <= : equal levels stay where they are (that is what makes it stable)
    mov   rdi, r15
    lea   rsi, [r15 - character_size]
    call  copy_record               ; slide record j-1 up one place
    dec   r14d
    jmp   .inner
.place:
    imul  eax, r14d, character_size
    lea   rdi, [r12 + rax]
    mov   rsi, key
    call  copy_record
    inc   ebx
    jmp   .outer
.done:
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret

_start:
    mov   rdi, party
    mov   esi, PARTY_COUNT
    call  sort_party
    mov   rbx, party
    xor   r12d, r12d
.show:
    lea   rdi, [rbx + character.name_len]
    call  write_p
    say   open
    movzx edi, byte [rbx + character.level]
    call  write_num
    say   close
    add   rbx, character_size
    inc   r12d
    cmp   r12d, PARTY_COUNT
    jb    .show
    mov   eax, 60
    xor   edi, edi
    syscall
