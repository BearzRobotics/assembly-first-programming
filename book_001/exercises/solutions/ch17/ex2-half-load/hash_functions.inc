# EXERCISE 2 SOLUTION: lib/hash_functions.inc with the growth limit changed from three quarters to one half (see hmap_reserve).
# Use it by putting its directory BEFORE the library on the include path:  llvm-mc ... -I ex2-half-load -I ../../../projects/ose-character-manager/lib
# hash_functions.inc - a hash function and an INDEX built on open addressing (Chapter 17).
#
# WHAT A HASH TABLE IS HERE.  The table does not hold keys or values. It holds one small slot per entry and nothing
# else, and it says WHERE an entry lives in data that the CALLER keeps (a column of names, a vec of records, ...):
#
#     slot (8 bytes, an array of them, the number of slots a power of two)
#
#          63               32 31                0
#         +------------------+-------------------+
#         |   row + 1        |   hash (32 bits)  |      an all-zero slot is EMPTY: a fresh allocation is zeroed
#         +------------------+-------------------+      (that is why the row is stored plus one: row 0 is not empty)
#
#     The entry for a key goes to slot  hash AND (slots - 1)  (its HOME slot). If that slot is taken, it goes to the
#     next free slot after it, wrapping round at the end (LINEAR PROBING). A lookup does the same walk and stops at the
#     first empty slot. Eight slots are one 64-byte cache line (Chapter 16): the walk reads a few lines, and it compares
#     the stored 32-bit hash BEFORE it touches the key. Only a slot whose hash matches makes the caller's `eq` function
#     look at the key bytes.
#
# THE hmap RECORD (32 bytes, the table's descriptor, like a vec):
#     hmap.slots  8   address of the slot array (0 while there is none)
#     hmap.mask   4   number of slots minus one (a power of two minus one)
#     hmap.count  4   how many entries are stored
#     hmap.eq     8   address of the caller's key-comparison function (called through a pointer: `call [rbx + hmap.eq]`)
#     hmap.ctx    8   a value handed to `eq` as its first argument (usually a pointer to the caller's data)
#
#   eq(rdi = ctx, esi = row, rdx = key bytes, ecx = key length) -> eax nonzero if row `row` of the caller's data has that key
#   (it may use any caller-saved register).
#
# THE RULES:
#   * The table is only an INDEX. The caller adds the data first (or after), and tells the table the row number.
#   * hmap_insert does NOT look for an existing equal key (several rows may share a key: a MULTIMAP). To make a SET or a
#     MAP, call hmap_find first and insert only on a miss; the words program of Chapter 17 does exactly that.
#   * Deleting uses BACKWARD SHIFT: after emptying a slot, later slots of the same run are moved up so that no lookup
#     passes through a hole. No tombstones.
#   * The table grows (doubles, rehashing from the STORED hashes: no key is read) when an insert would make it more than
#     three quarters full. The first table has 16 slots.
#   * Rows are plain numbers. If the caller moves a row (swap-remove) it calls hmap_retarget; if it slides rows
#     (order-preserving removal and insertion) it calls hmap_shift.
#   * Out of memory is reported as 0; the table is then unchanged and still valid.
# System V AMD64 convention; results in rax / eax.

.intel_syntax noprefix

.equ hmap.slots, 0
.equ hmap.mask, 8
.equ hmap.count, 12
.equ hmap.eq, 16
.equ hmap.ctx, 24
.equ hmap_size, 32
.equ HMAP_MIN_SLOTS, 16

.text

# hash_fnv1a(rdi = bytes, rsi = length) -> eax = the 32-bit FNV-1a hash
# Start from an odd constant; for every byte: XOR it in, then multiply by a prime. The multiply carries each bit upward
# into the high bits and the XOR of the next byte stirs the low bits again, so every input bit ends up affecting the
# bits we use to pick the slot (the LOW bits, because the mask keeps those).
hash_fnv1a:
    mov   eax, 0x811c9dc5
    xor   ecx, ecx
.Lhash_fnv1a_next:
    cmp   rcx, rsi
    jae   .Lhash_fnv1a_done
    movzx edx, byte ptr [rdi + rcx]
    xor   eax, edx
    imul  eax, eax, 0x01000193
    inc   rcx
    jmp   .Lhash_fnv1a_next
.Lhash_fnv1a_done:
    ret

# hash_fnv1a_fold(rdi = bytes, rsi = length) -> eax: the same, but the letters A-Z count as a-z (names are compared
# without regard to case, so equal names must have equal hashes). Only A-Z are folded, as in the party's name compare.
hash_fnv1a_fold:
    mov   eax, 0x811c9dc5
    xor   ecx, ecx
.Lhash_fnv1a_fold_next:
    cmp   rcx, rsi
    jae   .Lhash_fnv1a_fold_done
    movzx edx, byte ptr [rdi + rcx]
    lea   r8d, [rdx - 'A']
    cmp   r8d, 25
    ja    .Lhash_fnv1a_fold_mix
    add   edx, 32                   # 'A'..'Z' become 'a'..'z'
.Lhash_fnv1a_fold_mix:
    xor   eax, edx
    imul  eax, eax, 0x01000193
    inc   rcx
    jmp   .Lhash_fnv1a_fold_next
.Lhash_fnv1a_fold_done:
    ret

# hmap_init(rdi = hmap*, rsi = eq function, rdx = ctx): an empty table with no storage yet
hmap_init:
    mov   qword ptr [rdi + hmap.slots], 0
    mov   dword ptr [rdi + hmap.mask], 0
    mov   dword ptr [rdi + hmap.count], 0
    mov   [rdi + hmap.eq], rsi
    mov   [rdi + hmap.ctx], rdx
    ret

# hmap_free(rdi = hmap*): give the slot array back; the table is empty again (eq and ctx are kept)
hmap_free:
    push  rbx
    mov   rbx, rdi
    mov   rdi, [rbx + hmap.slots]
    call  mem_free
    mov   qword ptr [rbx + hmap.slots], 0
    mov   dword ptr [rbx + hmap.mask], 0
    mov   dword ptr [rbx + hmap.count], 0
    pop   rbx
    ret

# hmap_clear(rdi = hmap*): remove every entry but keep the storage (to rebuild the index from the caller's data)
hmap_clear:
    mov   rdx, rdi
    mov   dword ptr [rdx + hmap.count], 0
    mov   rdi, [rdx + hmap.slots]
    test  rdi, rdi
    jz    .Lhmap_clear_done
    mov   ecx, [rdx + hmap.mask]
    inc   ecx                       # the number of slots
    xor   eax, eax
    cld
    rep stosq                       # zero 8 bytes per slot
.Lhmap_clear_done:
    ret

# hmap_grow(rdi = hmap*, esi = new number of slots, a power of two larger than the current one) -> eax = 1, or 0 if out of memory
# (internal) Every live slot is placed again in the new array, in the order of the old array, using the hash stored in
# the slot. No key is read and no `eq` is called.
hmap_grow:
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    mov   rbx, rdi
    mov   r12d, esi
    mov   edi, r12d
    shl   rdi, 3                    # 8 bytes per slot
    call  mem_alloc
    test  rax, rax
    jz    .Lhmap_grow_fail
    mov   r13, rax                  # the new array
    mov   r14, [rbx + hmap.slots]   # the old array (0 if there was none)
    mov   r15d, [rbx + hmap.mask]
    inc   r15d                      # the old number of slots
    test  r14, r14
    jz    .Lhmap_grow_install
    lea   r9d, [r12 - 1]            # the new mask
    xor   ecx, ecx
.Lhmap_grow_next:
    cmp   ecx, r15d
    jae   .Lhmap_grow_release
    mov   rax, [r14 + rcx*8]
    inc   ecx
    test  rax, rax
    jz    .Lhmap_grow_next
    mov   edx, eax                  # the stored hash
    and   edx, r9d                  # its home slot in the NEW array
.Lhmap_grow_probe:
    cmp   qword ptr [r13 + rdx*8], 0
    je    .Lhmap_grow_place
    inc   edx
    and   edx, r9d
    jmp   .Lhmap_grow_probe
.Lhmap_grow_place:
    mov   [r13 + rdx*8], rax
    jmp   .Lhmap_grow_next
.Lhmap_grow_release:
    mov   rdi, r14
    call  mem_free
.Lhmap_grow_install:
    mov   [rbx + hmap.slots], r13
    lea   eax, [r12 - 1]
    mov   [rbx + hmap.mask], eax
    mov   eax, 1
    jmp   .Lhmap_grow_out
.Lhmap_grow_fail:
    xor   eax, eax
.Lhmap_grow_out:
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret

# hmap_reserve(rdi = hmap*, esi = extra) -> eax = 1 if `extra` more entries can be inserted without any further
# allocation (growing now if necessary), or 0 if memory ran out. Callers that must not fail half way (the OSE party)
# reserve first and insert afterwards.
hmap_reserve:
    push  rbx
    push  r12
    push  r13
    mov   rbx, rdi
    mov   eax, [rbx + hmap.count]
    mov   edx, esi
    add   rax, rdx                  # entries needed
    xor   r12d, r12d                # the number of slots now
    cmp   qword ptr [rbx + hmap.slots], 0
    je    .Lhmap_reserve_have
    mov   r12d, [rbx + hmap.mask]
    inc   r12d
.Lhmap_reserve_have:
    mov   r13d, r12d
.Lhmap_reserve_check:               # does `needed` fit under three quarters of the slots?   needed*4 <= slots*3
    mov   rdx, r12                  # EXERCISE 2: the limit is one half (needed*2 <= slots), not three quarters
    lea   rcx, [rax*2]
    cmp   rcx, rdx
    jbe   .Lhmap_reserve_sized
    add   r12d, r12d
    cmp   r12d, HMAP_MIN_SLOTS
    jae   .Lhmap_reserve_check
    mov   r12d, HMAP_MIN_SLOTS
    jmp   .Lhmap_reserve_check
.Lhmap_reserve_sized:
    mov   eax, 1
    cmp   r12d, r13d
    je    .Lhmap_reserve_out        # it already fits
    mov   rdi, rbx
    mov   esi, r12d
    call  hmap_grow
.Lhmap_reserve_out:
    pop   r13
    pop   r12
    pop   rbx
    ret

# hmap_insert(rdi = hmap*, esi = hash, edx = row) -> eax = 1, or 0 if out of memory (the table is then unchanged)
# Does not check whether an equal key is already present (see the rules at the top).
hmap_insert:
    push  rbx
    push  r12
    push  r13
    mov   rbx, rdi
    mov   r12d, esi
    mov   r13d, edx
    mov   esi, 1
    call  hmap_reserve              # rdi is still the table
    test  eax, eax
    jz    .Lhmap_insert_out
    mov   rdi, [rbx + hmap.slots]
    mov   ecx, [rbx + hmap.mask]
    mov   eax, r12d
    and   eax, ecx                  # the home slot
.Lhmap_insert_probe:
    cmp   qword ptr [rdi + rax*8], 0
    je    .Lhmap_insert_place
    inc   eax
    and   eax, ecx                  # the next slot, wrapping round
    jmp   .Lhmap_insert_probe
.Lhmap_insert_place:
    lea   rdx, [r13 + 1]            # row + 1, so that a slot holding row 0 is not all zeros
    shl   rdx, 32
    mov   ecx, r12d
    or    rdx, rcx                  # the hash in the low half
    mov   [rdi + rax*8], rdx
    inc   dword ptr [rbx + hmap.count]
    mov   eax, 1
.Lhmap_insert_out:
    pop   r13
    pop   r12
    pop   rbx
    ret

# hmap_find(rdi = hmap*, esi = hash, rdx = key, ecx = key length) -> rax = row, or -1 if there is none;
#                                                                     edx = how many slots were read
# Returns the first match in probe order. hmap_find_min returns the match with the LOWEST row instead, which it can
# only know after reading the whole run of occupied slots (it is for tables that allow equal keys: the OSE party).
hmap_find:
    xor   r8d, r8d
    jmp   hmap_search
hmap_find_min:
    mov   r8d, 1

# hmap_search: the shared walk. r8d = 0 stops at the first match, 1 keeps going to the end of the run.
hmap_search:
    push  rbp
    mov   rbp, rsp
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    sub   rsp, 40                   # [rsp] best row   [rsp+8] slots read   [rsp+16] mode   [rsp+24] row being tried
    mov   rbx, rdi
    mov   r12d, esi
    mov   r13, rdx
    mov   r14d, ecx
    mov   qword ptr [rsp], -1
    mov   qword ptr [rsp + 8], 0
    mov   [rsp + 16], r8
    cmp   qword ptr [rbx + hmap.slots], 0
    je    .Lhmap_search_done
    mov   r15d, r12d
    and   r15d, [rbx + hmap.mask]   # start at the home slot
.Lhmap_search_next:
    inc   qword ptr [rsp + 8]
    mov   rax, [rbx + hmap.slots]
    mov   rax, [rax + r15*8]
    test  rax, rax
    jz    .Lhmap_search_done        # an empty slot ends the run: the key is not further on
    cmp   eax, r12d
    jne   .Lhmap_search_step        # a different hash: the key bytes are never read
    shr   rax, 32
    dec   eax                       # the row
    mov   [rsp + 24], rax
    mov   rdi, [rbx + hmap.ctx]
    mov   esi, eax
    mov   rdx, r13
    mov   ecx, r14d
    call  qword ptr [rbx + hmap.eq] # does that row really have this key?
    test  eax, eax
    jz    .Lhmap_search_step
    mov   rax, [rsp + 24]
    cmp   qword ptr [rsp + 16], 0
    je    .Lhmap_search_first
    mov   rcx, [rsp]
    cmp   rcx, -1
    je    .Lhmap_search_record
    cmp   rax, rcx
    jae   .Lhmap_search_step        # not lower than the best so far
.Lhmap_search_record:
    mov   [rsp], rax
    jmp   .Lhmap_search_step
.Lhmap_search_first:
    mov   [rsp], rax
    jmp   .Lhmap_search_done
.Lhmap_search_step:
    inc   r15d
    and   r15d, [rbx + hmap.mask]
    jmp   .Lhmap_search_next
.Lhmap_search_done:
    mov   rax, [rsp]
    mov   rdx, [rsp + 8]
    add   rsp, 40
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    pop   rbp
    ret

# hmap_remove(rdi = hmap*, esi = hash, edx = row) -> eax = 1 if the entry (hash, row) was there and is gone, else 0
# The entry is found by its HASH AND ROW, so no key is compared (the caller knows which row it means), and equal keys
# in other rows are left alone. Then BACKWARD SHIFT: look at the slots after the hole, and move one into the hole if
# its home slot is not strictly after the hole (it would otherwise become unreachable, since a lookup starts at the
# home slot). Repeat from the slot that was moved, until an empty slot is reached.
hmap_remove:
    mov   r8, [rdi + hmap.slots]
    test  r8, r8
    jz    .Lhmap_remove_no
    mov   r9d, [rdi + hmap.mask]
    mov   edx, edx
    lea   rax, [rdx + 1]
    shl   rax, 32
    mov   ecx, esi
    or    rax, rcx                  # the slot we are looking for
    mov   r10d, esi
    and   r10d, r9d                 # start at the home slot
.Lhmap_remove_find:
    mov   r11, [r8 + r10*8]
    test  r11, r11
    jz    .Lhmap_remove_no
    cmp   r11, rax
    je    .Lhmap_remove_found
    inc   r10d
    and   r10d, r9d
    jmp   .Lhmap_remove_find
.Lhmap_remove_found:
.ifdef HASH_CONTROL_NO_SHIFT
    jmp   .Lhmap_remove_clear       # (test control: delete without the backward shift; see Chapter 17's Makefile)
.endif
    mov   ecx, r10d                 # j: the slot being examined; r10d (i) is the hole
.Lhmap_remove_scan:
    inc   ecx
    and   ecx, r9d
    mov   r11, [r8 + rcx*8]
    test  r11, r11
    jz    .Lhmap_remove_clear       # the run ends: nothing more to move
    mov   edx, r11d
    and   edx, r9d                  # j's home slot
    mov   esi, ecx
    sub   esi, edx
    and   esi, r9d                  # how far j sits from its home
    mov   edx, ecx
    sub   edx, r10d
    and   edx, r9d                  # how far j is from the hole
    cmp   esi, edx
    jb    .Lhmap_remove_scan        # home is between the hole and j: moving j would put it before its home
    mov   [r8 + r10*8], r11         # move j into the hole ...
    mov   r10d, ecx                 # ... and the hole is now where j was
    jmp   .Lhmap_remove_scan
.Lhmap_remove_clear:
    mov   qword ptr [r8 + r10*8], 0
    dec   dword ptr [rdi + hmap.count]
    mov   eax, 1
    ret
.Lhmap_remove_no:
    xor   eax, eax
    ret

# hmap_retarget(rdi = hmap*, esi = hash, edx = old row, ecx = new row) -> eax = 1 if the entry was found and now says
# `new row`, else 0. Swap-remove moves the LAST row into a hole; this is the one-slot update that keeps the index right.
hmap_retarget:
    mov   r8, [rdi + hmap.slots]
    test  r8, r8
    jz    .Lhmap_retarget_no
    mov   r9d, [rdi + hmap.mask]
    mov   edx, edx
    lea   rax, [rdx + 1]
    shl   rax, 32
    mov   edx, esi
    or    rax, rdx                  # the slot we are looking for
    mov   r10d, esi
    and   r10d, r9d
.Lhmap_retarget_find:
    mov   r11, [r8 + r10*8]
    test  r11, r11
    jz    .Lhmap_retarget_no
    cmp   r11, rax
    je    .Lhmap_retarget_found
    inc   r10d
    and   r10d, r9d
    jmp   .Lhmap_retarget_find
.Lhmap_retarget_found:
    mov   ecx, ecx
    inc   rcx
    shl   rcx, 32
    mov   edx, esi
    or    rcx, rdx
    mov   [r8 + r10*8], rcx
    mov   eax, 1
    ret
.Lhmap_retarget_no:
    xor   eax, eax
    ret

# hmap_shift(rdi = hmap*, esi = from, edx = delta, +1 or -1): every entry whose row is `from` or more has its row changed by
# delta. One pass over all the slots: this is the price of an order-preserving remove (delta -1, from = removed row + 1)
# or insert (delta +1, from = the new row, before the new entry itself is inserted). A swap-remove needs only
# hmap_retarget, which is one slot.
hmap_shift:
    mov   r8, [rdi + hmap.slots]
    test  r8, r8
    jz    .Lhmap_shift_done
    mov   ecx, [rdi + hmap.mask]
    inc   ecx                       # the number of slots
    movsxd r9, edx
    shl   r9, 32                    # the change, in the upper half of a slot
    mov   r10d, esi
    inc   r10d                      # compare against row + 1, as stored
.Lhmap_shift_next:
    mov   rax, [r8]
    test  rax, rax
    jz    .Lhmap_shift_skip
    mov   r11, rax
    shr   r11, 32
    cmp   r11d, r10d
    jb    .Lhmap_shift_skip
    add   rax, r9                   # the low half (the hash) is untouched: r9's low half is zero
    mov   [r8], rax
.Lhmap_shift_skip:
    add   r8, 8
    dec   ecx
    jnz   .Lhmap_shift_next
.Lhmap_shift_done:
    ret

# hmap_displacements(rdi = hmap*, rsi = 16 dwords) -> eax = the largest displacement
# Fills the buffer with a histogram: dword d counts the entries that sit d slots after their home slot (15 means 15 or
# more). Displacement 0 means "found at once". It is how far a successful lookup has to walk beyond the first slot.
hmap_displacements:
    mov   r8, [rdi + hmap.slots]
    mov   r9d, [rdi + hmap.mask]
    mov   rdi, rsi
    mov   ecx, 16
    xor   eax, eax
    cld
    rep stosd                       # zero the 16 counters
    xor   eax, eax                  # the largest displacement so far
    test  r8, r8
    jz    .Lhmap_displacements_done
    xor   ecx, ecx                  # slot index
.Lhmap_displacements_next:
    cmp   ecx, r9d
    ja    .Lhmap_displacements_done
    mov   r10, [r8 + rcx*8]
    inc   ecx
    test  r10, r10
    jz    .Lhmap_displacements_next
    mov   edx, ecx
    dec   edx                       # this slot's index
    mov   r11d, r10d
    and   r11d, r9d                 # its home
    sub   edx, r11d
    and   edx, r9d                  # displacement
    cmp   edx, eax
    jbe   .Lhmap_displacements_count
    mov   eax, edx
.Lhmap_displacements_count:
    cmp   edx, 15
    jbe   .Lhmap_displacements_bin
    mov   edx, 15
.Lhmap_displacements_bin:
    inc   dword ptr [rsi + rdx*4]
    jmp   .Lhmap_displacements_next
.Lhmap_displacements_done:
    ret
