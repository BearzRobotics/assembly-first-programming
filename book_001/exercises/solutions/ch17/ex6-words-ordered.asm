# ex6-words-ordered.asm - words.asm (Chapter 17) with exercise 6: a new command `o WORD` deletes WORD and KEEPS THE ORDER of the other
# rows: both columns slide down (vec_remove), and the index is told with hmap_shift that every later row is now one lower.
#   o WORD   ->   removed WORD (N)       d WORD still does the swap-remove of the chapter
# (Original header follows.)
# words.asm - a MAP from words to numbers, built the data-oriented way (Chapter 17).
#
# The data lives in two COLUMNS, as in Chapter 16: `keys` (a vec of 33-byte entries: a length byte and up to 32 letters)
# and `vals` (a vec of dwords). Row r of the two columns is one entry of the map. The hash table `h` is only an INDEX
# that says which row holds a key; it never holds a key itself.
#
# Commands, one per line:
#   p WORD N   put: set WORD to N (adds a row, or updates the one that is there)
#   g WORD     get: print WORD's number
#   d WORD     delete: remove WORD's row by SWAP-REMOVE (the last row moves into the hole) and fix the index
#   n          how many words, and how many slots the table has
#   k          the keys, in row order (the order they sit in the column, which is NOT the order of the table)
#   t          the table, slot by slot: the stored hash and row of every occupied slot
#   h          a histogram of displacements: how far entries sit from their home slot
# Build: make    Run: printf 'p apple 3\np pear 5\ng pear\nt\n' | ./words
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "hash.inc"
.include "vec.inc"

.equ WORD_MAX, 32
.equ ENTRY, WORD_MAX + 1            # a key entry: length byte + up to 32 letters

.data
defstr m_put, "put "
defstr m_eq, " = "
defstr m_new, " (new)\n"
defstr m_was, " (was "
defstr m_close, ")\n"
defstr m_paren, " ("
defstr m_missing, ": missing\n"
defstr m_deleted, "deleted "
defstr m_words, " words, "
defstr m_slots, " slots\n"
defstr m_keys, "keys:"
defstr m_none, " (none)"
defstr m_space, " "
defstr m_nl, "\n"
defstr m_slot, "slot "
defstr m_colon, ": "
defstr m_hash, "hash "
defstr m_row, " row "
defstr m_empty, "table is empty\n"
defstr m_disp, "disp "
defstr m_bar, "#"
defstr m_unknown, "unknown command\n"
defstr m_nomem, "out of memory\n"
defstr m_removed, "removed "
hexdigits: .ascii "0123456789abcdef"

.bss
keys:   .skip vec_size
vals:   .skip vec_size
h:      .skip hmap_size
line:   .skip 128
hist:   .skip 64
entry:  .skip 40
hexbuf: .skip 8

.text
# words_eq(rdi = the keys vec, esi = row, rdx = key bytes, ecx = key length) -> eax = 1 if that row's key is equal
words_eq:
    mov   eax, esi
    imul  rax, rax, ENTRY
    add   rax, [rdi + vec.data]     # the row's entry
    movzx r8d, byte ptr [rax]
    cmp   r8d, ecx
    jne   .Lwords_eq_no             # different lengths cannot be equal
    xor   r9d, r9d
.Lwords_eq_next:
    cmp   r9d, ecx
    jae   .Lwords_eq_yes
    mov   r10b, [rax + 1 + r9]
    cmp   r10b, [rdx + r9]
    jne   .Lwords_eq_no
    inc   r9d
    jmp   .Lwords_eq_next
.Lwords_eq_yes:
    mov   eax, 1
    ret
.Lwords_eq_no:
    xor   eax, eax
    ret

# lookup(rdi = word, rsi = length) -> rax = row or -1
lookup:
    push  rbx
    push  r12
    push  r13
    mov   rbx, rdi
    mov   r12, rsi
    call  hash_fnv1a
    mov   rdi, offset h
    mov   esi, eax
    mov   rdx, rbx
    mov   ecx, r12d
    call  hmap_find
    pop   r13
    pop   r12
    pop   rbx
    ret

# write_hex8(edi = value): eight lowercase hexadecimal digits
write_hex8:
    lea   rsi, [rip + hexbuf]
    lea   r8, [rip + hexdigits]
    mov   ecx, 8
.Lwrite_hex8_next:
    rol   edi, 4                    # bring the top four bits to the bottom
    mov   eax, edi
    and   eax, 15
    mov   al, [r8 + rax]
    mov   [rsi], al
    inc   rsi
    dec   ecx
    jnz   .Lwrite_hex8_next
    lea   rdi, [rip + hexbuf]
    mov   esi, 8
    jmp   write_buf

# put_word(rdi = word, rsi = length, edx = value)
put_word:
    push  rbp
    mov   rbp, rsp
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    sub   rsp, 56                   # [rsp] = a 33-byte key entry
    mov   rbx, rdi
    mov   r12, rsi
    mov   r13d, edx
    call  lookup                    # (rdi, rsi are still the word)
    cmp   rax, -1
    jne   .Lput_word_update
    mov   r14d, [rip + keys + vec.len]      # the row the new entry will get
    mov   byte ptr [rsp], r12b
    lea   rdi, [rsp + 1]
    mov   rsi, rbx
    mov   rcx, r12
    cld
    rep movsb
    mov   rdi, offset keys
    mov   rsi, rsp
    call  vec_push
    test  rax, rax
    jz    .Lput_word_nomem
    mov   [rsp + 40], r13d
    mov   rdi, offset vals
    lea   rsi, [rsp + 40]
    call  vec_push
    test  rax, rax
    jz    .Lput_word_undo_key
    mov   rdi, rbx
    mov   rsi, r12
    call  hash_fnv1a
    mov   rdi, offset h
    mov   esi, eax
    mov   edx, r14d
    call  hmap_insert
    test  eax, eax
    jz    .Lput_word_undo_both
    say   m_put
    mov   rdi, rbx
    mov   rsi, r12
    call  write_buf
    say   m_eq
    mov   edi, r13d
    call  write_num
    say   m_new
    jmp   .Lput_word_out
.Lput_word_undo_both:
    mov   rdi, offset vals
    xor   esi, esi
    call  vec_pop
.Lput_word_undo_key:
    mov   rdi, offset keys
    xor   esi, esi
    call  vec_pop
.Lput_word_nomem:
    say   m_nomem
    jmp   .Lput_word_out
.Lput_word_update:
    mov   r14, rax                  # the row
    mov   rdi, offset vals
    mov   esi, r14d
    call  vec_get
    mov   r15d, [rax]               # the old value
    mov   [rax], r13d
    say   m_put
    mov   rdi, rbx
    mov   rsi, r12
    call  write_buf
    say   m_eq
    mov   edi, r13d
    call  write_num
    say   m_was
    mov   edi, r15d
    call  write_num
    say   m_close
.Lput_word_out:
    add   rsp, 56
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    pop   rbp
    ret

# get_word(rdi = word, rsi = length)
get_word:
    push  rbx
    push  r12
    push  r13
    mov   rbx, rdi
    mov   r12, rsi
    call  lookup
    cmp   rax, -1
    je    .Lget_word_missing
    mov   r13, rax
    mov   rdi, rbx
    mov   rsi, r12
    call  write_buf
    say   m_eq
    mov   rdi, offset vals
    mov   esi, r13d
    call  vec_get
    mov   edi, [rax]
    call  write_num
    say   m_nl
    jmp   .Lget_word_out
.Lget_word_missing:
    mov   rdi, rbx
    mov   rsi, r12
    call  write_buf
    say   m_missing
.Lget_word_out:
    pop   r13
    pop   r12
    pop   rbx
    ret

# delete_word(rdi = word, rsi = length): swap-remove, and keep the index in step
delete_word:
    push  rbp
    mov   rbp, rsp
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    sub   rsp, 56                   # [rsp] = a 33-byte key entry; [rsp + 40] = the hash of the key that moves; [rsp + 44] = its value
    mov   rbx, rdi
    mov   r12, rsi
    call  lookup
    cmp   rax, -1
    je    .Ldelete_word_missing
    mov   r13d, eax                 # the row to remove
    mov   rdi, offset vals
    mov   esi, r13d
    call  vec_get
    mov   r15d, [rax]               # its value, for the message
    mov   rdi, rbx
    mov   rsi, r12
    call  hash_fnv1a
    mov   rdi, offset h
    mov   esi, eax
    mov   edx, r13d
    call  hmap_remove               # 1. the removed row's entry leaves the index
    mov   r14d, [rip + keys + vec.len]
    dec   r14d                      # the last row
    cmp   r13d, r14d
    je    .Ldelete_word_pop         # removing the last row: nothing moves
    mov   rdi, offset keys
    mov   esi, r14d
    call  vec_get
    mov   rsi, rax
    lea   rdi, [rsp]
    mov   ecx, ENTRY
    cld
    rep movsb                       # a copy of the last key, in [rsp]
    movzx esi, byte ptr [rsp]
    lea   rdi, [rsp + 1]
    call  hash_fnv1a                # its hash, for the index
    mov   [rsp + 40], eax
    mov   rdi, offset vals
    mov   esi, r14d
    call  vec_get
    mov   eax, [rax]
    mov   [rsp + 44], eax           # the last row's value
    mov   rdi, offset keys
    mov   esi, r13d
    call  vec_get
    mov   rdi, rax                  # 2. the last row's key moves into the hole ...
    lea   rsi, [rsp]
    mov   ecx, ENTRY
    cld
    rep movsb
    mov   rdi, offset vals
    mov   esi, r13d
    call  vec_get
    mov   edx, [rsp + 44]
    mov   [rax], edx                # ... and its value
    mov   rdi, offset h
    mov   esi, [rsp + 40]
    mov   edx, r14d
    mov   ecx, r13d
.ifndef WORDS_CONTROL_NO_RETARGET   # (test control: leave this call out and the tests must fail; see the Makefile)
    call  hmap_retarget             # 3. the moved entry's slot now says "row r13"
.endif
.Ldelete_word_pop:
    mov   rdi, offset keys
    xor   esi, esi
    call  vec_pop
    mov   rdi, offset vals
    xor   esi, esi
    call  vec_pop
    say   m_deleted
    mov   rdi, rbx
    mov   rsi, r12
    call  write_buf
    say   m_paren
    mov   edi, r15d
    call  write_num
    say   m_close
    jmp   .Ldelete_word_out
.Ldelete_word_missing:
    mov   rdi, rbx
    mov   rsi, r12
    call  write_buf
    say   m_missing
.Ldelete_word_out:
    add   rsp, 56
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    pop   rbp
    ret

# ordered_delete(rdi = word, rsi = length): remove the row, keep the order of the others
ordered_delete:
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    mov   rbx, rdi
    mov   r12, rsi
    call  lookup
    cmp   rax, -1
    je    .Lordered_delete_missing
    mov   r13d, eax                 # the row
    mov   rdi, offset vals
    mov   esi, r13d
    call  vec_get
    mov   r15d, [rax]               # its value, for the message
    mov   rdi, rbx
    mov   rsi, r12
    call  hash_fnv1a
    mov   rdi, offset h
    mov   esi, eax
    mov   edx, r13d
    call  hmap_remove               # 1. the row's entry leaves the index
    lea   esi, [r13 + 1]
    mov   rdi, offset h
    mov   edx, -1
    call  hmap_shift                # 2. every later row is about to move down one place: so say so
    mov   rdi, offset keys
    mov   esi, r13d
    call  vec_remove                # 3. both columns slide down
    mov   rdi, offset vals
    mov   esi, r13d
    call  vec_remove
    say   m_removed
    mov   rdi, rbx
    mov   rsi, r12
    call  write_buf
    say   m_paren
    mov   edi, r15d
    call  write_num
    say   m_close
    jmp   .Lordered_delete_out
.Lordered_delete_missing:
    mov   rdi, rbx
    mov   rsi, r12
    call  write_buf
    say   m_missing
.Lordered_delete_out:
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret

# show_count()
show_count:
    mov   edi, [rip + keys + vec.len]
    call  write_num
    say   m_words
    xor   edi, edi
    cmp   qword ptr [rip + h + hmap.slots], 0
    je    .Lshow_count_print
    mov   edi, [rip + h + hmap.mask]
    inc   edi
.Lshow_count_print:
    call  write_num
    say   m_slots
    ret

# show_keys(): the words in row order
show_keys:
    push  rbx
    say   m_keys
    cmp   dword ptr [rip + keys + vec.len], 0
    jne   .Lshow_keys_some
    say   m_none
    jmp   .Lshow_keys_end
.Lshow_keys_some:
    xor   ebx, ebx
.Lshow_keys_next:
    say   m_space
    mov   rdi, offset keys
    mov   esi, ebx
    call  vec_get
    movzx esi, byte ptr [rax]
    lea   rdi, [rax + 1]
    call  write_buf
    inc   ebx
    cmp   ebx, [rip + keys + vec.len]
    jb    .Lshow_keys_next
.Lshow_keys_end:
    say   m_nl
    pop   rbx
    ret

# show_table(): every occupied slot, in slot order
show_table:
    push  rbx
    push  r12
    push  r13
    cmp   dword ptr [rip + h + hmap.count], 0
    jne   .Lshow_table_some
    say   m_empty
    jmp   .Lshow_table_out
.Lshow_table_some:
    xor   ebx, ebx                  # slot number
.Lshow_table_next:
    cmp   ebx, [rip + h + hmap.mask]
    ja    .Lshow_table_out
    mov   rax, [rip + h + hmap.slots]
    mov   r12, [rax + rbx*8]
    inc   ebx
    test  r12, r12
    jz    .Lshow_table_next
    say   m_slot
    lea   edi, [rbx - 1]
    call  write_num
    say   m_colon
    say   m_hash
    mov   edi, r12d
    call  write_hex8
    say   m_row
    mov   r13, r12
    shr   r13, 32
    dec   r13d                      # the row
    mov   edi, r13d
    call  write_num
    say   m_space
    mov   rdi, offset keys
    mov   esi, r13d
    call  vec_get
    movzx esi, byte ptr [rax]
    lea   rdi, [rax + 1]
    call  write_buf
    say   m_nl
    jmp   .Lshow_table_next
.Lshow_table_out:
    pop   r13
    pop   r12
    pop   rbx
    ret

# show_hist(): how far each entry sits from its home slot
show_hist:
    push  rbx
    push  r12
    push  r13
    mov   rdi, offset h
    lea   rsi, [rip + hist]
    call  hmap_displacements
    xor   ebx, ebx
.Lshow_hist_next:
    lea   rax, [rip + hist]
    mov   r12d, [rax + rbx*4]
    test  r12d, r12d
    jz    .Lshow_hist_skip
    say   m_disp
    mov   edi, ebx
    call  write_num
    say   m_colon
    mov   edi, r12d
    call  write_num
    say   m_space
    mov   r13d, r12d
    cmp   r13d, 60
    jbe   .Lshow_hist_bar
    mov   r13d, 60                  # at most 60 marks
.Lshow_hist_bar:
    say   m_bar
    dec   r13d
    jnz   .Lshow_hist_bar
    say   m_nl
.Lshow_hist_skip:
    inc   ebx
    cmp   ebx, 16
    jb    .Lshow_hist_next
    pop   r13
    pop   r12
    pop   rbx
    ret

# word_end(rdi = start, rsi = bytes left) -> rax = the length of the word that starts there (it ends at a space or at the end of the line)
word_end:
    xor   eax, eax
.Lword_end_next:
    cmp   rax, rsi
    jae   .Lword_end_done
    cmp   byte ptr [rdi + rax], ' '
    je    .Lword_end_done
    inc   rax
    jmp   .Lword_end_next
.Lword_end_done:
    ret

_start:
    mov   rdi, offset keys
    mov   esi, ENTRY
    call  vec_init
    mov   rdi, offset vals
    mov   esi, 4
    call  vec_init
    mov   rdi, offset h
    lea   rsi, [rip + words_eq]
    mov   rdx, offset keys
    call  hmap_init
.L_start_read:
    mov   rdi, offset line
    mov   esi, 100
    call  read_line
    cmp   rax, -1
    je    .L_start_exit
    test  edx, edx
    jnz   .L_start_unknown          # a line that was too long
    mov   r12, rax                  # the line's length
    test  r12, r12
    jz    .L_start_unknown
    movzx ebx, byte ptr [rip + line]
    cmp   bl, 'n'
    je    .L_start_n
    cmp   bl, 'k'
    je    .L_start_k
    cmp   bl, 't'
    je    .L_start_t
    cmp   bl, 'h'
    je    .L_start_h
    cmp   bl, 'p'
    je    .L_start_word_cmd
    cmp   bl, 'g'
    je    .L_start_word_cmd
    cmp   bl, 'd'
    je    .L_start_word_cmd
    cmp   bl, 'o'
    jne   .L_start_unknown
.L_start_word_cmd:                  # "c WORD" or, for p, "p WORD N"
    cmp   r12, 3
    jb    .L_start_unknown
    cmp   byte ptr [rip + line + 1], ' '
    jne   .L_start_unknown
    lea   rdi, [rip + line + 2]
    lea   rsi, [r12 - 2]
    call  word_end
    mov   r13, rax                  # the word's length
    test  r13, r13
    jz    .L_start_unknown
    cmp   r13, WORD_MAX
    ja    .L_start_unknown
    cmp   bl, 'p'
    je    .L_start_put
    lea   rax, [r13 + 2]
    cmp   rax, r12
    jne   .L_start_unknown          # g and d take exactly one word
    lea   rdi, [rip + line + 2]
    mov   rsi, r13
    cmp   bl, 'g'
    je    .L_start_get
    cmp   bl, 'o'
    je    .L_start_ordered
    call  delete_word
    jmp   .L_start_read
.L_start_ordered:
    call  ordered_delete
    jmp   .L_start_read
.L_start_get:
    call  get_word
    jmp   .L_start_read
.L_start_put:
    lea   rax, [r13 + 3]            # the number starts after "p ", the word, and a space
    cmp   rax, r12
    jae   .L_start_unknown          # no number
    lea   rcx, [rip + line]
    cmp   byte ptr [rcx + r13 + 2], ' '
    jne   .L_start_unknown
    lea   rdi, [rcx + r13 + 3]
    mov   rsi, r12
    sub   rsi, rax                  # digits left
    call  parse_uint
    test  edx, edx
    jnz   .L_start_unknown
    mov   edx, eax
    lea   rdi, [rip + line + 2]
    mov   rsi, r13
    call  put_word
    jmp   .L_start_read
.L_start_n:
    cmp   r12, 1
    jne   .L_start_unknown
    call  show_count
    jmp   .L_start_read
.L_start_k:
    cmp   r12, 1
    jne   .L_start_unknown
    call  show_keys
    jmp   .L_start_read
.L_start_t:
    cmp   r12, 1
    jne   .L_start_unknown
    call  show_table
    jmp   .L_start_read
.L_start_h:
    cmp   r12, 1
    jne   .L_start_unknown
    call  show_hist
    jmp   .L_start_read
.L_start_unknown:
    say   m_unknown
    jmp   .L_start_read
.L_start_exit:
    mov   rdi, offset h
    call  hmap_free
    mov   rdi, offset keys
    call  vec_free
    mov   rdi, offset vals
    call  vec_free
    mov   eax, 60
    xor   edi, edi
    syscall
