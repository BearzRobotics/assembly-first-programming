# party_functions.inc - a party of characters stored as COLUMNS: one vec per field (Chapter 16).
#
# A character record (character.inc) is 52 bytes. In memory the party does not keep records. It keeps seven vecs, and
# character i is the i-th element of each:
#
#     column   record bytes          size   vec element size
#     xp       character.xp            4        4
#     hp_max   character.hp_max        2        2
#     hp_cur   character.hp_cur        2        2
#     name     character.name_len..    33       33       (the length byte and the 32 characters: a length-prefixed string)
#     class    character.class_id      1        1
#     level    character.level         1        1
#     scores   character.scores       6        6
#
# The padding of the record is simply not stored. A `party` is seven vec descriptors in a row (party_size bytes): column 0
# comes first, so [party + vec.len] is the number of characters, exactly as it was when the party was one vec of records.
#
# THE RULES (the same as for a vec, and one more):
#   * Whole characters cross the boundary as RECORDS in a buffer the caller owns: party_get GATHERS a character's fields
#     from the columns into a record, party_set and party_push and party_insert SCATTER a record into the columns.
#   * Work that needs only a few fields uses the columns directly: party_find_name reads the name column only, and
#     party_total_xp and party_heal_all read one or two columns. (Look at the list command in character.asm for a
#     caller that reads the name and level columns by hand.)
#   * Keep an INDEX, never an address: any push or insert can move every column's storage.
#   * Every change to the set of characters is made HERE (push, insert, remove): the columns are in step because no other
#     code touches their lengths. If memory runs out half way, the columns already changed are put back.
# System V AMD64 convention; results in rax / eax.

.intel_syntax noprefix

.equ PARTY_COLS, 7
.equ party_size, PARTY_COLS * vec_size
# the offset of each column's vec inside a party
.equ party.xp, 0 * vec_size
.equ party.hp_max, 1 * vec_size
.equ party.hp_cur, 2 * vec_size
.equ party.name, 3 * vec_size
.equ party.class, 4 * vec_size
.equ party.level, 5 * vec_size
.equ party.scores, 6 * vec_size
.equ NAME_ENTRY, NAME_MAX + 1       # the name column's element: length byte + 32 characters

.section .rodata
# one pair of bytes per column: where its field starts inside a character record, and how many bytes it is
party_layout:
    .byte character.xp, 4
    .byte character.hp_max, 2
    .byte character.hp_cur, 2
    .byte character.name_len, NAME_ENTRY
    .byte character.class_id, 1
    .byte character.level, 1
    .byte character.scores, ABILITY_COUNT
party_bias:                         # 0x8000 in each of eight 16-bit lanes (see party_heal_all)
    .fill 8, 2, 0x8000
party_ones:                         # 1 in each of eight 16-bit lanes (see party_hurt_all)
    .fill 8, 2, 1

.text

# party_init(rdi = party*)
party_init:
    push  rbx
    push  r12
    push  r13
    mov   rbx, rdi
    lea   r12, [rip + party_layout]
    xor   r13d, r13d
.Lparty_init_next:
    mov   rdi, rbx
    movzx esi, byte ptr [r12 + 1]   # the column's element size
    call  vec_init
    add   rbx, vec_size
    add   r12, 2
    inc   r13d
    cmp   r13d, offset PARTY_COLS
    jb    .Lparty_init_next
    pop   r13
    pop   r12
    pop   rbx
    ret

# party_free(rdi = party*): give every column's storage back
party_free:
    push  rbx
    push  r12
    push  r13
    mov   rbx, rdi
    xor   r13d, r13d
.Lparty_free_next:
    mov   rdi, rbx
    call  vec_free
    add   rbx, vec_size
    inc   r13d
    cmp   r13d, offset PARTY_COLS
    jb    .Lparty_free_next
    pop   r13
    pop   r12
    pop   rbx
    ret

# party_from_records(rdi = party*, rsi = vec* of character records) -> eax = 1, or 0 if memory ran out
# Build a NEW party (rdi is initialised here: it need not have been) from a vec of whole records, such as a parsed save file
# yields. On failure the new party has been freed again. Used at the edge of the program, where data arrives as records.
party_from_records:
    push  rbx
    push  r12
    push  r13
    push  r14
    mov   rbx, rdi
    mov   r12, rsi
    call  party_init
    xor   r13d, r13d
.Lparty_from_records_next:
    cmp   r13d, [r12 + vec.len]
    jae   .Lparty_from_records_ok
    mov   rdi, r12
    mov   esi, r13d
    call  vec_get
    mov   rdi, rbx
    mov   rsi, rax
    call  party_push
    test  eax, eax
    jz    .Lparty_from_records_nomem
    inc   r13d
    jmp   .Lparty_from_records_next
.Lparty_from_records_nomem:
    mov   rdi, rbx
    call  party_free
    xor   eax, eax
    jmp   .Lparty_from_records_out
.Lparty_from_records_ok:
    mov   eax, 1
.Lparty_from_records_out:
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret

# party_get(rdi = party*, esi = index, rdx = record*) -> eax = 1, or 0 if there is no such character
# GATHER: copy the character's field out of each column into its place in the record. The record's padding is not touched.
party_get:
    cmp   esi, [rdi + party.xp + vec.len]
    jae   .Lparty_get_none
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    mov   rbx, rdi
    mov   r14d, esi
    mov   r15, rdx
    lea   r12, [rip + party_layout]
    xor   r13d, r13d
.Lparty_get_next:
    mov   rdi, rbx
    mov   esi, r14d
    call  vec_get                   # the element: an address inside this column's storage
    mov   rsi, rax
    movzx edx, byte ptr [r12]
    lea   rdi, [r15 + rdx]          # where this field lives in the record
    movzx ecx, byte ptr [r12 + 1]
    cld
    rep movsb
    add   rbx, vec_size
    add   r12, 2
    inc   r13d
    cmp   r13d, offset PARTY_COLS
    jb    .Lparty_get_next
    mov   eax, 1
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret
.Lparty_get_none:
    xor   eax, eax
    ret

# party_set(rdi = party*, esi = index, rdx = record*) -> eax = 1, or 0 if there is no such character
# SCATTER: copy each field of the record into its column, over the character that is there.
party_set:
    cmp   esi, [rdi + party.xp + vec.len]
    jae   .Lparty_set_none
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    mov   rbx, rdi
    mov   r14d, esi
    mov   r15, rdx
    lea   r12, [rip + party_layout]
    xor   r13d, r13d
.Lparty_set_next:
    mov   rdi, rbx
    mov   esi, r14d
    call  vec_get
    mov   rdi, rax                  # destination: the element in the column
    movzx edx, byte ptr [r12]
    lea   rsi, [r15 + rdx]          # source: the field in the record
    movzx ecx, byte ptr [r12 + 1]
    cld
    rep movsb
    add   rbx, vec_size
    add   r12, 2
    inc   r13d
    cmp   r13d, offset PARTY_COLS
    jb    .Lparty_set_next
    mov   eax, 1
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret
.Lparty_set_none:
    xor   eax, eax
    ret

# party_push(rdi = party*, rsi = record*) -> eax = 1, or 0 if memory ran out (the party is then unchanged)
party_push:
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    sub   rsp, 48                   # a scratch element for the rollback
    mov   r14, rdi
    mov   r15, rsi
    mov   rbx, rdi
    lea   r12, [rip + party_layout]
    xor   r13d, r13d
.Lparty_push_next:
    mov   rdi, rbx
    movzx eax, byte ptr [r12]
    lea   rsi, [r15 + rax]
    call  vec_push
    test  rax, rax
    jz    .Lparty_push_failed
    add   rbx, vec_size
    add   r12, 2
    inc   r13d
    cmp   r13d, offset PARTY_COLS
    jb    .Lparty_push_next
    mov   eax, 1
    jmp   .Lparty_push_out
.Lparty_push_failed:                # columns 0 .. r13d-1 got the new element: take it off again
    mov   rbx, r14
.Lparty_push_undo:
    test  r13d, r13d
    jz    .Lparty_push_undone
    mov   rdi, rbx
    xor   esi, esi                  # discard the element
    call  vec_pop
    add   rbx, vec_size
    dec   r13d
    jmp   .Lparty_push_undo
.Lparty_push_undone:
    xor   eax, eax
.Lparty_push_out:
    add   rsp, 48
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret

# party_insert(rdi = party*, esi = index, rdx = record*) -> eax = 1, or 0 if memory ran out (the party is then unchanged)
# index may equal the number of characters (that appends). Later characters move up one place, in every column.
party_insert:
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    push  rbp
    sub   rsp, 8
    mov   r14, rdi
    mov   ebp, esi
    mov   r15, rdx
    mov   rbx, rdi
    lea   r12, [rip + party_layout]
    xor   r13d, r13d
.Lparty_insert_next:
    mov   rdi, rbx
    mov   esi, ebp
    movzx eax, byte ptr [r12]
    lea   rdx, [r15 + rax]
    call  vec_insert
    test  rax, rax
    jz    .Lparty_insert_failed
    add   rbx, vec_size
    add   r12, 2
    inc   r13d
    cmp   r13d, offset PARTY_COLS
    jb    .Lparty_insert_next
    mov   eax, 1
    jmp   .Lparty_insert_out
.Lparty_insert_failed:
    mov   rbx, r14
.Lparty_insert_undo:
    test  r13d, r13d
    jz    .Lparty_insert_undone
    mov   rdi, rbx
    mov   esi, ebp
    call  vec_remove
    add   rbx, vec_size
    dec   r13d
    jmp   .Lparty_insert_undo
.Lparty_insert_undone:
    xor   eax, eax
.Lparty_insert_out:
    add   rsp, 8
    pop   rbp
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret

# party_remove(rdi = party*, esi = index) -> eax = 1, or 0 if there is no such character
# Later characters slide down one place in every column, so the ORDER of the party is kept.
party_remove:
    cmp   esi, [rdi + party.xp + vec.len]
    jae   .Lparty_remove_none
    push  rbx
    push  r12
    push  r13
    mov   rbx, rdi
    mov   r12d, esi
    xor   r13d, r13d
.Lparty_remove_next:
    mov   rdi, rbx
    mov   esi, r12d
    call  vec_remove
    add   rbx, vec_size
    inc   r13d
    cmp   r13d, offset PARTY_COLS
    jb    .Lparty_remove_next
    mov   eax, 1
    pop   r13
    pop   r12
    pop   rbx
    ret
.Lparty_remove_none:
    xor   eax, eax
    ret

# party_find_name(rdi = party*, rsi = text, edx = length) -> rax = index or -1, rdx = characters examined
# A LINEAR SEARCH over the name column only: 33 bytes per character instead of 52, and no other field is read.
# The comparison ignores upper/lower case for the letters A-Z (not for other bytes: setting bit 5 of every byte would
# also change '@', '[', and others). Different lengths cannot be equal, so that is checked first.
party_find_name:
    push  rbx
    mov   r8d, [rdi + party.name + vec.len]
    mov   r9, [rdi + party.name + vec.data]
    xor   ebx, ebx                  # index
.Lparty_find_name_next:
    cmp   ebx, r8d
    jae   .Lparty_find_name_missing
    movzx eax, byte ptr [r9]        # the entry's length byte
    cmp   eax, edx
    jne   .Lparty_find_name_skip
    xor   ecx, ecx
.Lparty_find_name_char:
    cmp   ecx, edx
    jae   .Lparty_find_name_found   # every byte matched
    movzx eax, byte ptr [r9 + 1 + rcx]
    movzx r10d, byte ptr [rsi + rcx]
    lea   r11d, [rax - 'A']
    cmp   r11d, 25
    ja    .Lparty_find_name_a_done
    add   eax, 32
.Lparty_find_name_a_done:
    lea   r11d, [r10 - 'A']
    cmp   r11d, 25
    ja    .Lparty_find_name_b_done
    add   r10d, 32
.Lparty_find_name_b_done:
    cmp   eax, r10d
    jne   .Lparty_find_name_skip
    inc   ecx
    jmp   .Lparty_find_name_char
.Lparty_find_name_skip:
    add   r9, NAME_ENTRY            # the next name: the stride is the ENTRY size
    inc   ebx
    jmp   .Lparty_find_name_next
.Lparty_find_name_found:
    mov   eax, ebx
    lea   edx, [rbx + 1]
    pop   rbx
    ret
.Lparty_find_name_missing:
    mov   rax, -1
    mov   edx, r8d
    pop   rbx
    ret

# party_total_xp(rdi = party*) -> eax = the sum of every character's xp (modulo 2^32)
# Reads ONE column, four values at a time with SSE2 (Chapter 16), then the leftover one to three values one at a time.
party_total_xp:
    mov   ecx, [rdi + party.xp + vec.len]
    mov   rsi, [rdi + party.xp + vec.data]
    pxor  xmm1, xmm1
    xor   eax, eax
    xor   edx, edx                  # how many values have been added
.Lparty_total_xp_four:
    lea   r8d, [rdx + 4]
    cmp   r8d, ecx
    ja    .Lparty_total_xp_rest     # fewer than four left
    movdqu xmm0, [rsi + rdx*4]
    paddd xmm1, xmm0
    mov   edx, r8d
    jmp   .Lparty_total_xp_four
.Lparty_total_xp_rest:
    pshufd xmm0, xmm1, 0x0E         # fold the four lane sums into lane 0
    paddd xmm1, xmm0
    pshufd xmm0, xmm1, 0x01
    paddd xmm1, xmm0
    movd  eax, xmm1
.Lparty_total_xp_one:
    cmp   edx, ecx
    jae   .Lparty_total_xp_done
    add   eax, [rsi + rdx*4]
    inc   edx
    jmp   .Lparty_total_xp_one
.Lparty_total_xp_done:
    ret

# party_total_hp(rdi = party*) -> eax = the sum of every character's current hit points (modulo 2^32)
party_total_hp:
    mov   ecx, [rdi + party.hp_cur + vec.len]
    mov   rsi, [rdi + party.hp_cur + vec.data]
    xor   eax, eax
    xor   edx, edx
.Lparty_total_hp_next:
    cmp   edx, ecx
    jae   .Lparty_total_hp_done
    movzx r8d, word ptr [rsi + rdx*2]
    add   eax, r8d
    inc   edx
    jmp   .Lparty_total_hp_next
.Lparty_total_hp_done:
    ret

# party_total_max_hp(rdi = party*) -> eax = the sum of every character's maximum hit points (modulo 2^32)
party_total_max_hp:
    mov   ecx, [rdi + party.hp_max + vec.len]
    mov   rsi, [rdi + party.hp_max + vec.data]
    xor   eax, eax
    xor   edx, edx
.Lparty_total_max_hp_next:
    cmp   edx, ecx
    jae   .Lparty_total_max_hp_done
    movzx r8d, word ptr [rsi + rdx*2]
    add   eax, r8d
    inc   edx
    jmp   .Lparty_total_max_hp_next
.Lparty_total_max_hp_done:
    ret

# party_heal_all(rdi = party*): every character with hp_cur < hp_max gains one hit point. Two columns, no branch per character.
# Eight characters at a time: pcmpgtw compares SIGNED 16-bit numbers, but hit points are unsigned (up to 65535), so both
# columns' values are first flipped with 0x8000 (xor), which maps the unsigned order onto the signed order. The compare
# then gives -1 where hp_cur < hp_max, and subtracting -1 adds one. The leftover one to seven characters are done one at a time.
party_heal_all:
    mov   ecx, [rdi + party.hp_cur + vec.len]
    mov   rsi, [rdi + party.hp_cur + vec.data]     # hp_cur column
    mov   rdx, [rdi + party.hp_max + vec.data]     # hp_max column
    movdqu xmm2, [rip + party_bias]
    xor   eax, eax                  # how many have been done
.Lparty_heal_all_eight:
    lea   r8d, [rax + 8]
    cmp   r8d, ecx
    ja    .Lparty_heal_all_rest
    movdqu xmm0, [rsi + rax*2]      # eight hp_cur
    movdqu xmm1, [rdx + rax*2]      # eight hp_max
    movdqa xmm3, xmm0
    pxor  xmm0, xmm2
    pxor  xmm1, xmm2
    pcmpgtw xmm1, xmm0              # -1 where hp_max > hp_cur (unsigned), else 0
    psubw xmm3, xmm1                # hp_cur + 1 where the mask is -1
    movdqu [rsi + rax*2], xmm3
    mov   eax, r8d
    jmp   .Lparty_heal_all_eight
.Lparty_heal_all_rest:
    cmp   eax, ecx
    jae   .Lparty_heal_all_done
    movzx r8d, word ptr [rsi + rax*2]
    cmp   r8w, [rdx + rax*2]
    jae   .Lparty_heal_all_full
    inc   r8d
    mov   [rsi + rax*2], r8w
.Lparty_heal_all_full:
    inc   eax
    jmp   .Lparty_heal_all_rest
.Lparty_heal_all_done:
    ret

# party_hurt_all(rdi = party*): every character loses one hit point, but never goes below 0. One column.
# psubusw is "packed subtract, UNSIGNED, SATURATING": eight 16-bit subtractions at once where a result that would go
# below 0 stays at 0. That is the floor, with no compare and no branch. The leftover one to seven are done one at a time.
party_hurt_all:
    mov   ecx, [rdi + party.hp_cur + vec.len]
    mov   rsi, [rdi + party.hp_cur + vec.data]
    movdqu xmm2, [rip + party_ones]
    xor   eax, eax
.Lparty_hurt_all_eight:
    lea   r8d, [rax + 8]
    cmp   r8d, ecx
    ja    .Lparty_hurt_all_rest
    movdqu xmm0, [rsi + rax*2]
    psubusw xmm0, xmm2
    movdqu [rsi + rax*2], xmm0
    mov   eax, r8d
    jmp   .Lparty_hurt_all_eight
.Lparty_hurt_all_rest:
    cmp   eax, ecx
    jae   .Lparty_hurt_all_done
    cmp   word ptr [rsi + rax*2], 0
    je    .Lparty_hurt_all_zero
    dec   word ptr [rsi + rax*2]
.Lparty_hurt_all_zero:
    inc   eax
    jmp   .Lparty_hurt_all_rest
.Lparty_hurt_all_done:
    ret
