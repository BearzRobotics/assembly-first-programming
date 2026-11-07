# Challenge: sort the party BY LEVEL, lowest first, keeping characters with equal levels in their original order
# (a STABLE sort). Insertion sort again, but the elements are 52-byte records, so "move" means copy a whole
# record, and the key needs a place to wait: a spare record, `key`.
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "character.inc"

.data
defstr open, " (level "
defstr close, ")\n"
.macro newchar name, level
1:  .fill character.name_len - (. - 1b), 1, 0
    .byte 3f - 2f                              # name_len
2:  .ascii "\name"                             # name ...
3:  .fill character.level - character.name - (3b - 2b), 1, 0   # ... padded with zeros to NAME_MAX
    .byte \level
    .fill character_size - (. - 1b), 1, 0      # padding at the end of the record
.endm
party:
    newchar "Zenobar the Grey", 3
    newchar "Pip Underbough", 1
    newchar "Isolde Verrane", 2
    newchar "Brannoc Thistledown", 1
.equ PARTY_COUNT, 4

.bss
key:    .skip character_size

.text
# copy_record(rdi = destination, rsi = source)
copy_record:
    mov   ecx, offset character_size
    cld
    rep movsb
    ret

# sort_party(rdi = first record, esi = count)
sort_party:
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    mov   r12, rdi
    mov   r13d, esi
    mov   ebx, 1                    # i: records 0 .. i-1 are already in order
.Lsort_party_outer:
    cmp   ebx, r13d
    jae   .Lsort_party_done
    imul  eax, ebx, offset character_size
    lea   rsi, [r12 + rax]
    mov   rdi, offset key
    call  copy_record               # key = record i
    mov   r14d, ebx                 # j = where the key would go
.Lsort_party_inner:
    test  r14d, r14d
    jz    .Lsort_party_place
    imul  eax, r14d, offset character_size
    lea   r15, [r12 + rax]          # &record j
    mov   cl, [r15 - character_size + character.level]     # the level of record j-1
    cmp   cl, [rip + key + character.level]
    jbe   .Lsort_party_place        # <= : equal levels stay where they are (that is what makes it stable)
    mov   rdi, r15
    lea   rsi, [r15 - character_size]
    call  copy_record               # slide record j-1 up one place
    dec   r14d
    jmp   .Lsort_party_inner
.Lsort_party_place:
    imul  eax, r14d, offset character_size
    lea   rdi, [r12 + rax]
    mov   rsi, offset key
    call  copy_record
    inc   ebx
    jmp   .Lsort_party_outer
.Lsort_party_done:
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret

_start:
    mov   rdi, offset party
    mov   esi, offset PARTY_COUNT
    call  sort_party
    mov   rbx, offset party
    xor   r12d, r12d
.L_start_show:
    lea   rdi, [rbx + character.name_len]
    call  write_p
    say   open
    movzx edi, byte ptr [rbx + character.level]
    call  write_num
    say   close
    add   rbx, offset character_size
    inc   r12d
    cmp   r12d, offset PARTY_COUNT
    jb    .L_start_show
    mov   eax, 60
    xor   edi, edi
    syscall
