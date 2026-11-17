# index.inc - a HASH INDEX on the party's name column (Chapter 17; the finished program of Chapter 26 keeps one: see index_build).
#
# The party (lib/party.inc) still keeps its seven columns and its order. The index is a SEPARATE little table that answers
# one question fast: "which row has this name?". It stores, for every character, the 32-bit hash of the lowercased name and the
# row number (8 bytes: eight to a cache line) and no names: when a stored hash matches, `name_eq` reads that one row of the name
# column to make sure. The party list, the sheet, the totals and everything else never look at the index.
#
# KEEPING THE INDEX TRUE is the price. Every operation that changes which name is in which row must say so:
#     add (push)            reserve room, push the character, insert (hash, new row)
#     remove (order kept)   remove (hash, row), then every later row moves down one: hmap_shift -1
#     undo (insert at row)  every row from there moves up one: hmap_shift +1, then insert (hash, row)
#     rename                remove (old hash, row), insert (new hash, row)
# `x` prints the index's statistics and runs `index_check`, which verifies all of this from scratch.
#
# Several characters may have the same name; a search answers the LOWEST row, as the linear search of Chapter 16 did
# (hmap_find_min).
.intel_syntax noprefix

.include "hash.inc"

.data
defstr x_head, "Name index: "
defstr x_in, " entries in "
defstr x_slots, " slots (load "
defstr x_pct, "%)\n"
defstr x_longest, "Longest probe (slots read): "
defstr x_last, "Last find (slots read, names compared): "
defstr x_comma, ", "
defstr x_none, "Last find: none yet\n"
defstr x_ok, "Index check: consistent\n"
defstr x_bad, "Index check: INCONSISTENT\n"

.bss
index:          .skip hmap_size
idx_eq_calls:   .skip 4
last_slots:     .skip 4
last_compares:  .skip 4
have_last:      .skip 4
idx_hist:       .skip 64
index_new:      .skip hmap_size                 # a second table, built beside the first when a file is loaded (index_build)

.text
# name_eq(rdi = the party, esi = row, rdx = text, ecx = length) -> eax = 1 if row's name equals the text, ignoring the case of A-Z
# This is the key comparison the hash table calls (through a pointer) when a stored hash matches.
name_eq:
    inc   dword ptr [rip + idx_eq_calls]
    mov   r8, [rdi + party.name + vec.data]
    mov   eax, esi
    imul  rax, rax, NAME_ENTRY
    add   r8, rax                   # the row's entry: a length byte and the letters
    movzx eax, byte ptr [r8]
    cmp   eax, ecx
    jne   .Lname_eq_no              # different lengths cannot be equal
    xor   r9d, r9d
.Lname_eq_next:
    cmp   r9d, ecx
    jae   .Lname_eq_yes
    movzx eax, byte ptr [r8 + 1 + r9]
    movzx r10d, byte ptr [rdx + r9]
    lea   r11d, [rax - 'A']
    cmp   r11d, 25
    ja    .Lname_eq_a
    add   eax, 32
.Lname_eq_a:
    lea   r11d, [r10 - 'A']
    cmp   r11d, 25
    ja    .Lname_eq_b
    add   r10d, 32
.Lname_eq_b:
    cmp   eax, r10d
    jne   .Lname_eq_no
    inc   r9d
    jmp   .Lname_eq_next
.Lname_eq_yes:
    mov   eax, 1
    ret
.Lname_eq_no:
    xor   eax, eax
    ret

# index_init(): an empty index whose key comparison reads the party's name column
index_init:
    mov   rdi, offset index
    lea   rsi, [rip + name_eq]
    mov   rdx, offset party
    jmp   hmap_init

# index_build(rdi = a table, rsi = a party's descriptors) -> eax = 1, or 0 if out of memory (then the table has no storage)
# Make an index of a WHOLE party at once: used by load, which builds the index of the new party beside the old one and
# swaps only when everything has worked (so a load that runs out of memory changes neither the party nor the index).
# The table's key comparison is name_eq with `rsi` as its party, so the new table is correct before the party is replaced.
index_build:
    push  rbx
    push  r12
    push  r13
    mov   rbx, rdi
    mov   r12, rsi
    lea   rsi, [rip + name_eq]
    mov   rdx, r12
    call  hmap_init
    mov   rdi, rbx
    mov   esi, [r12 + vec.len]
    call  hmap_reserve              # room for every row first: the inserts below cannot fail
    test  eax, eax
    jz    .Lindex_build_fail
    xor   r13d, r13d
.Lindex_build_next:
    cmp   r13d, [r12 + vec.len]
    jae   .Lindex_build_ok
    mov   rdi, [r12 + party.name + vec.data]
    mov   eax, r13d
    imul  rax, rax, NAME_ENTRY
    add   rdi, rax
    movzx esi, byte ptr [rdi]
    inc   rdi
    call  hash_fnv1a_fold
    mov   rdi, rbx
    mov   esi, eax
    mov   edx, r13d
    call  hmap_insert
    inc   r13d
    jmp   .Lindex_build_next
.Lindex_build_ok:
    mov   eax, 1
    jmp   .Lindex_build_out
.Lindex_build_fail:
    mov   rdi, rbx
    call  hmap_free
    xor   eax, eax
.Lindex_build_out:
    pop   r13
    pop   r12
    pop   rbx
    ret

# index_swap_in(): the table built by index_build (index_new) replaces the index; call it right after the party was replaced
index_swap_in:
    mov   rdi, offset index
    call  hmap_free
    mov   rsi, offset index_new
    mov   rdi, offset index
    mov   ecx, hmap_size
    cld
    rep movsb
    mov   qword ptr [rip + index + hmap.ctx], offset party   # its key comparison now reads the party itself
    mov   dword ptr [rip + have_last], 0
    ret

# index_hash_row(esi = row) -> eax = the hash of the name in that row; rdi = its letters, esi = its length
index_hash_row:
    mov   rdi, [rip + party + party.name + vec.data]
    mov   eax, esi
    imul  rax, rax, NAME_ENTRY
    add   rdi, rax
    movzx esi, byte ptr [rdi]
    inc   rdi
    jmp   hash_fnv1a_fold

# index_find(rdi = text, esi = length) -> rax = the lowest row with that name, or -1
# Remembers how many slots were read and how many names were compared, for the `x` command.
index_find:
    push  rbx
    push  r12
    push  r13
    mov   rbx, rdi
    mov   r12d, esi
    mov   dword ptr [rip + idx_eq_calls], 0
    mov   esi, r12d
    call  hash_fnv1a_fold           # (rdi is the text)
    mov   rdi, offset index
    mov   esi, eax
    mov   rdx, rbx
    mov   ecx, r12d
    call  hmap_find_min
    mov   [rip + last_slots], edx
    mov   ecx, [rip + idx_eq_calls]
    mov   [rip + last_compares], ecx
    mov   dword ptr [rip + have_last], 1
    pop   r13
    pop   r12
    pop   rbx
    ret

# index_reserve() -> eax = 1 if one more entry can be inserted without failing (growing the table now if needed)
index_reserve:
    mov   rdi, offset index
    mov   esi, 1
    jmp   hmap_reserve

# index_add_row(esi = row): the name now in `row` gets an entry (call index_reserve first, so that this cannot fail)
index_add_row:
    push  rbx
    mov   ebx, esi
    call  index_hash_row
    mov   rdi, offset index
    mov   esi, eax
    mov   edx, ebx
    call  hmap_insert
    pop   rbx
    ret

# index_drop_row(esi = row): call BEFORE the row is removed from the party. Its entry leaves the index, and every later
# row moves down one place.
index_drop_row:
    push  rbx
    mov   ebx, esi
    call  index_hash_row
    mov   rdi, offset index
    mov   esi, eax
    mov   edx, ebx
    call  hmap_remove
.ifndef INDEXBUG                    # (test control, see the Makefile: leave the shift out and the tests must fail)
    mov   rdi, offset index
    lea   esi, [rbx + 1]
    mov   edx, -1
    call  hmap_shift
.endif
    pop   rbx
    ret

# index_open_row(esi = row): call AFTER a character was inserted into the party at `row`. The rows from there on moved up one
# place, then the new character's entry goes in (index_reserve first).
index_open_row:
    push  rbx
    mov   ebx, esi
    mov   rdi, offset index
    mov   edx, 1
    call  hmap_shift                # esi = row is already in place
    mov   esi, ebx
    call  index_add_row
    pop   rbx
    ret

# index_check() -> eax = 1 if the index agrees with the party
# For every row: its entry is there (hmap_retarget to the same row finds it and changes nothing), and a search for its name
# answers a row that is not higher than its own. And the table holds exactly as many entries as the party has rows.
index_check:
    push  rbx
    push  r12
    push  r13
    mov   eax, [rip + party + vec.len]
    cmp   eax, [rip + index + hmap.count]
    jne   .Lindex_check_bad
    xor   ebx, ebx
.Lindex_check_next:
    cmp   ebx, [rip + party + vec.len]
    jae   .Lindex_check_ok
    mov   esi, ebx
    call  index_hash_row
    mov   r12d, eax                 # the hash
    mov   r13, rdi                  # the letters
    mov   rdi, offset index
    mov   esi, r12d
    mov   edx, ebx
    mov   ecx, ebx
    call  hmap_retarget
    test  eax, eax
    jz    .Lindex_check_bad         # no entry for this row
    mov   esi, ebx
    call  index_hash_row            # again, for the length
    mov   rdi, offset index
    mov   ecx, esi
    mov   rdx, r13
    mov   esi, r12d
    call  hmap_find_min
    cmp   rax, -1
    je    .Lindex_check_bad
    cmp   rax, rbx
    ja    .Lindex_check_bad         # the search must answer this row or an earlier one with the same name
    inc   ebx
    jmp   .Lindex_check_next
.Lindex_check_ok:
    mov   eax, 1
    jmp   .Lindex_check_out
.Lindex_check_bad:
    xor   eax, eax
.Lindex_check_out:
    pop   r13
    pop   r12
    pop   rbx
    ret

# index_stats(): the `x` command
index_stats:
    push  rbx
    push  r12
    push  r13
    say   x_head
    mov   edi, [rip + index + hmap.count]
    call  write_num
    say   x_in
    xor   r12d, r12d                # the number of slots (0 if the table has no storage)
    cmp   qword ptr [rip + index + hmap.slots], 0
    je    .Lindex_stats_have
    mov   r12d, [rip + index + hmap.mask]
    inc   r12d
.Lindex_stats_have:
    mov   edi, r12d
    call  write_num
    say   x_slots
    xor   edi, edi
    test  r12d, r12d
    jz    .Lindex_stats_pct
    mov   eax, [rip + index + hmap.count]
    imul  eax, eax, 100
    xor   edx, edx
    div   r12d
    mov   edi, eax
.Lindex_stats_pct:
    call  write_num
    say   x_pct
    say   x_longest
    xor   ebx, ebx                  # 0 when the index is empty, else the largest displacement + 1
    cmp   dword ptr [rip + index + hmap.count], 0
    je    .Lindex_stats_longest
    mov   rdi, offset index
    lea   rsi, [rip + idx_hist]
    call  hmap_displacements
    lea   ebx, [rax + 1]
.Lindex_stats_longest:
    mov   edi, ebx
    call  write_num
    say   m_nl_x
    cmp   dword ptr [rip + have_last], 0
    jne   .Lindex_stats_last
    say   x_none
    jmp   .Lindex_stats_check
.Lindex_stats_last:
    say   x_last
    mov   edi, [rip + last_slots]
    call  write_num
    say   x_comma
    mov   edi, [rip + last_compares]
    call  write_num
    say   m_nl_x
.Lindex_stats_check:
    call  index_check
    test  eax, eax
    jz    .Lindex_stats_bad
    say   x_ok
    jmp   .Lindex_stats_out
.Lindex_stats_bad:
    say   x_bad
.Lindex_stats_out:
    pop   r13
    pop   r12
    pop   rbx
    ret

.data
defstr m_nl_x, "\n"
