# bitset_functions.inc - a growable list of BITS: a set of small integers, one bit each (Chapter 20).
#
# A bitset is a small record (16 bytes) that DESCRIBES an array of 64-bit words on the heap:
#
#     bitset.data  8 bytes   address of the words (0 while there are none)
#     bitset.len   4 bytes   how many bits are in use: the valid indexes are 0 .. len-1
#     bitset.cap   4 bytes   how many 64-bit WORDS the storage has
#
# Bit i lives in word i / 64, at bit position i % 64 (bit 0 of word 0 is the first). THE INVARIANT: every bit at or above
# `len` is zero, so counting and searching never need to look at `len` again; every function here keeps it true.
#
# A bitset is the right shape for "which of the party's characters are marked", "is this slot taken", and any set of
# small numbers. Besides the usual test/set/clear it can INSERT and REMOVE a bit in the middle, shifting every later bit,
# which is what a column of flags must do when the column beside it has a character inserted or removed.
#
# THE RULES are a vec's (Chapter 15): every function takes the bitset in rdi; out of memory is reported (eax = 0) and
# changes nothing; bitset_free gives the storage back and leaves an empty, reusable bitset.
#   bitset_init(rdi)                        an empty bitset (no storage)
#   bitset_free(rdi)
#   bitset_push(rdi, esi = bit)             append one bit (0 or 1) -> eax = 1, or 0 if out of memory
#   bitset_insert_at(rdi, esi = i, edx = bit)   insert a bit at index i (0 <= i <= len), later bits move up one -> eax
#   bitset_remove_at(rdi, esi = i)          remove bit i, later bits move down one -> eax = the removed bit, or -1
#   bitset_test(rdi, esi = i) -> eax        0 or 1 (0 for an index past the end)
#   bitset_set / bitset_clear / bitset_toggle(rdi, esi = i) -> eax = the bit's OLD value, or -1 for an index past the end
#   bitset_count(rdi) -> eax                how many bits are 1 (POPCNT)
#   bitset_next(rdi, esi = from) -> eax     the index of the first 1 at or after `from`, or -1 (TZCNT)
#   bitset_or / bitset_and / bitset_andnot(rdi = dst, rsi = a, rdx = b)
#                                           dst = a | b, a & b, a & ~b: all three must have the same len; dst may be a or b
# System V AMD64 convention.

.intel_syntax noprefix

.equ bitset.data, 0
.equ bitset.len, bitset.data + 8
.equ bitset.cap, bitset.len + 4
.equ bitset_size, 16

.text

# bitset_init(rdi = bitset*)
bitset_init:
    mov   qword ptr [rdi + bitset.data], 0
    mov   dword ptr [rdi + bitset.len], 0
    mov   dword ptr [rdi + bitset.cap], 0
    ret

# bitset_free(rdi = bitset*)
bitset_free:
    push  rbx
    mov   rbx, rdi
    mov   rdi, [rbx + bitset.data]
    call  mem_free
    mov   qword ptr [rbx + bitset.data], 0
    mov   dword ptr [rbx + bitset.len], 0
    mov   dword ptr [rbx + bitset.cap], 0
    pop   rbx
    ret

# bitset_reserve(rdi = bitset*, esi = bits) -> eax = 1 if there is room for `bits` bits, growing the storage if needed
# (internal helper). New words are zero (mem_resize zero-fills), which keeps the invariant.
bitset_reserve:
    lea   eax, [rsi + 63]
    shr   eax, 6                    # words needed
    cmp   eax, [rdi + bitset.cap]
    jbe   .Lbitset_reserve_yes
    push  rbx
    push  r12
    push  r13
    mov   rbx, rdi
    mov   r12d, [rbx + bitset.cap]
    add   r12d, r12d                # double ...
    cmp   r12d, eax
    cmovb r12d, eax                 # ... or take what is needed, if that is more
    cmp   r12d, 4
    jae   .Lbitset_reserve_size
    mov   r12d, 4                   # start with at least four words (256 bits)
.Lbitset_reserve_size:
    mov   rdi, [rbx + bitset.data]
    lea   rsi, [r12*8]
    call  mem_resize
    test  rax, rax
    jz    .Lbitset_reserve_no
    mov   [rbx + bitset.data], rax
    mov   [rbx + bitset.cap], r12d
    mov   eax, 1
    jmp   .Lbitset_reserve_out
.Lbitset_reserve_no:
    xor   eax, eax
.Lbitset_reserve_out:
    pop   r13
    pop   r12
    pop   rbx
    ret
.Lbitset_reserve_yes:
    mov   eax, 1
    ret

# bitset_push(rdi = bitset*, esi = bit) -> eax = 1, or 0 if out of memory
bitset_push:
    mov   edx, esi
    mov   esi, [rdi + bitset.len]
    jmp   bitset_insert_at

# bitset_insert_at(rdi = bitset*, esi = i, edx = bit) -> eax = 1, or 0 if i > len or memory ran out
# Every bit from i upward moves one place up: within each word that is a shift left by one, and the bit that falls off the
# top of a word becomes bit 0 of the next (SHLD shifts a word left and fills the gap from another word). The words are
# handled from the TOP down, so each is read before it is changed. The word that holds bit i is done last, by masks.
bitset_insert_at:
    cmp   esi, [rdi + bitset.len]
    ja    .Lbitset_insert_at_bad
    push  rbx
    push  r12
    push  r13
    mov   rbx, rdi
    mov   r12d, esi                 # i
    mov   r13d, edx                 # the new bit
    mov   esi, [rbx + bitset.len]
    inc   esi                       # room for len + 1 bits
    call  bitset_reserve
    test  eax, eax
    jz    .Lbitset_insert_at_out
    mov   rdi, [rbx + bitset.data]
    mov   eax, [rbx + bitset.len]
    shr   eax, 6                    # eax = k: the word that will hold the new top bit (the bit numbered len)
    mov   edx, r12d
    shr   edx, 6                    # edx = w: the word that holds bit i
.Lbitset_insert_at_up:              # for k = top down to w + 1:  word[k] = word[k] << 1 | word[k-1] >> 63
    cmp   eax, edx
    jbe   .Lbitset_insert_at_word
    mov   r8, [rdi + rax*8]
    mov   r9, [rdi + rax*8 - 8]
    shld  r8, r9, 1
    mov   [rdi + rax*8], r8
    dec   eax
    jmp   .Lbitset_insert_at_up
.Lbitset_insert_at_word:            # word w: bits below position b stay, the new bit goes at b, the rest move up one
    mov   ecx, r12d                 # cl = b = i % 64 (shifts use only the low six bits of cl)
    mov   r8, [rdi + rdx*8]
    mov   r9d, 1
    shl   r9, cl
    dec   r9                        # r9 = mask of the bits below b
    mov   rax, r8
    and   rax, r9                   # the low part, unchanged
    not   r9
    and   r8, r9
    shl   r8, 1                     # the high part, one place up
    or    rax, r8
    mov   r10d, r13d
    shl   r10, cl                   # the new bit, at position b
    or    rax, r10
    mov   [rdi + rdx*8], rax
    inc   dword ptr [rbx + bitset.len]
    mov   eax, 1
.Lbitset_insert_at_out:
    pop   r13
    pop   r12
    pop   rbx
    ret
.Lbitset_insert_at_bad:
    xor   eax, eax
    ret

# bitset_remove_at(rdi = bitset*, esi = i) -> eax = the bit that was removed, or -1 if i >= len
# The mirror image: every bit above i moves DOWN one place (SHRD), from the bottom up. For the word that holds bit i, the
# shifted word is blended in with a mask: bits below b keep their old values, bits from b up take the shifted ones.
bitset_remove_at:
    mov   edx, [rdi + bitset.len]
    cmp   esi, edx
    jae   .Lbitset_remove_at_bad
    mov   r10, [rdi + bitset.data]
    lea   r11d, [rdx + 63]
    shr   r11d, 6                   # r11 = the number of words in use
    mov   ecx, esi
    shr   ecx, 6                    # ecx = w: the word that holds bit i
    mov   r8, [r10 + rcx*8]
    xor   r9d, r9d
    lea   eax, [rcx + 1]
    cmp   eax, r11d
    jae   .Lbitset_remove_at_have_next
    mov   r9, [r10 + rax*8]         # r9 = the next word (0 if there is none): its bit 0 falls into bit 63 of word w
.Lbitset_remove_at_have_next:
    mov   rax, r8                   # rax = the shifted word w:  (word[w] >> 1) | (next << 63)
    shrd  rax, r9, 1
    push  rcx                       # keep w; the shifts below need cl
    mov   ecx, esi                  # cl = b = i % 64
    mov   edx, 1
    shl   rdx, cl
    dec   rdx                       # rdx = mask of the bits below b
    mov   rsi, r8                   # (the removed bit is bit b of the old word)
    shr   rsi, cl
    and   esi, 1                    # esi = the removed bit
    and   r8, rdx                   # keep the bits below b from the old word
    not   rdx
    and   rax, rdx                  # take the bits from b up from the shifted word
    or    rax, r8
    pop   rcx
    mov   [r10 + rcx*8], rax
    inc   ecx                       # now the words above w, from the bottom up: word[k] = word[k] >> 1 | word[k+1] << 63
.Lbitset_remove_at_down:
    cmp   ecx, r11d
    jae   .Lbitset_remove_at_done
    mov   rax, [r10 + rcx*8]
    xor   r9d, r9d
    lea   edx, [rcx + 1]
    cmp   edx, r11d
    jae   .Lbitset_remove_at_last
    mov   r9, [r10 + rdx*8]
.Lbitset_remove_at_last:
    shrd  rax, r9, 1
    mov   [r10 + rcx*8], rax
    inc   ecx
    jmp   .Lbitset_remove_at_down
.Lbitset_remove_at_done:
    dec   dword ptr [rdi + bitset.len]
    mov   eax, esi
    ret
.Lbitset_remove_at_bad:
    mov   eax, -1
    ret

# bitset_test(rdi = bitset*, esi = i) -> eax = 0 or 1 (0 for an index past the end)
bitset_test:
    xor   eax, eax
    cmp   esi, [rdi + bitset.len]
    jae   .Lbitset_test_out
    mov   rdx, [rdi + bitset.data]
    mov   ecx, esi
    shr   ecx, 6
    mov   rdx, [rdx + rcx*8]
    bt    rdx, rsi                  # the register form of BT uses the bit number modulo 64: CF = bit i % 64
    setc  al
.Lbitset_test_out:
    ret

# bitset_set / bitset_clear / bitset_toggle(rdi = bitset*, esi = i) -> eax = the bit's old value, or -1 (past the end)
bitset_set:
    mov   r9d, 0
    jmp   bitset_change
bitset_clear:
    mov   r9d, 1
    jmp   bitset_change
bitset_toggle:
    mov   r9d, 2
bitset_change:                      # r9d: 0 = set, 1 = clear, 2 = toggle
    cmp   esi, [rdi + bitset.len]
    jae   .Lbitset_change_bad
    mov   r8, [rdi + bitset.data]
    mov   ecx, esi
    shr   ecx, 6
    lea   r8, [r8 + rcx*8]          # r8 = the address of the word
    mov   rdx, [r8]
    cmp   r9d, 1
    ja    .Lbitset_change_toggle
    je    .Lbitset_change_clear
    bts   rdx, rsi                  # BTS: CF = the old bit, then the bit is set
    jmp   .Lbitset_change_done
.Lbitset_change_clear:
    btr   rdx, rsi                  # BTR: CF = the old bit, then the bit is cleared
    jmp   .Lbitset_change_done
.Lbitset_change_toggle:
    btc   rdx, rsi                  # BTC: CF = the old bit, then the bit is flipped
.Lbitset_change_done:
    mov   [r8], rdx
    setc  al
    movzx eax, al
    ret
.Lbitset_change_bad:
    mov   eax, -1
    ret

# bitset_count(rdi = bitset*) -> eax = how many bits are 1
bitset_count:
    mov   r8, [rdi + bitset.data]
    mov   ecx, [rdi + bitset.len]
    add   ecx, 63
    shr   ecx, 6                    # words in use
    xor   eax, eax
    xor   edx, edx
.Lbitset_count_next:
    cmp   edx, ecx
    jae   .Lbitset_count_done
    popcnt r9, [r8 + rdx*8]
    add   eax, r9d
    inc   edx
    jmp   .Lbitset_count_next
.Lbitset_count_done:
    ret

# bitset_next(rdi = bitset*, esi = from) -> eax = the index of the first 1 bit at or after `from`, or -1
# Look at the word that holds `from` with the bits below it masked off, then at each following word: the first word that is
# not zero holds the answer, and TZCNT (trailing zero count) says where in the word.
bitset_next:
    mov   r8, [rdi + bitset.data]
    mov   r9d, [rdi + bitset.len]
    cmp   esi, r9d
    jae   .Lbitset_next_none
    add   r9d, 63
    shr   r9d, 6                    # words in use
    mov   edx, esi
    shr   edx, 6                    # edx = the word being looked at
    mov   ecx, esi                  # cl = from % 64
    mov   rax, -1
    shl   rax, cl                   # a mask of the bits at or above `from` (within the first word)
    and   rax, [r8 + rdx*8]
.Lbitset_next_word:
    test  rax, rax
    jnz   .Lbitset_next_found
    inc   edx
    cmp   edx, r9d
    jae   .Lbitset_next_none
    mov   rax, [r8 + rdx*8]
    jmp   .Lbitset_next_word
.Lbitset_next_found:
    tzcnt rax, rax                  # the position of the lowest 1 bit
    shl   edx, 6
    add   eax, edx
    ret
.Lbitset_next_none:
    mov   eax, -1
    ret

# bitset_or / bitset_and / bitset_andnot(rdi = dst, rsi = a, rdx = b): dst = a | b,  a & b,  a & ~b  (a word at a time:
# 64 elements per instruction). The three bitsets must have the same len.
bitset_or:
    xor   r9d, r9d
    jmp   bitset_combine
bitset_and:
    mov   r9d, 1
    jmp   bitset_combine
bitset_andnot:
    mov   r9d, 2
bitset_combine:
    mov   ecx, [rdi + bitset.len]
    add   ecx, 63
    shr   ecx, 6
    mov   r10, [rdi + bitset.data]
    mov   r11, [rsi + bitset.data]
    mov   rdx, [rdx + bitset.data]
    xor   eax, eax
.Lbitset_combine_next:
    cmp   eax, ecx
    jae   .Lbitset_combine_done
    mov   r8, [r11 + rax*8]         # a's word
    cmp   r9d, 1
    ja    .Lbitset_combine_andnot
    je    .Lbitset_combine_and
    or    r8, [rdx + rax*8]
    jmp   .Lbitset_combine_store
.Lbitset_combine_and:
    and   r8, [rdx + rax*8]
    jmp   .Lbitset_combine_store
.Lbitset_combine_andnot:
    mov   rsi, [rdx + rax*8]
    andn  r8, rsi, r8               # ANDN: r8 = ~rsi & r8
.Lbitset_combine_store:
    mov   [r10 + rax*8], r8
    inc   eax
    jmp   .Lbitset_combine_next
.Lbitset_combine_done:
    ret
