# bench.asm - finding a name: a linear scan of the names column against the hash index (Chapter 17).
#
# 5000 names, "name0" ... "name4999", stored as a COLUMN of 33-byte entries (a length byte and up to 32 letters), exactly like
# the party's name column. Then 5000 lookups, one for every name, in a scrambled order. Two ways to answer each:
#   linear   compare the length, then the letters, of each name from the start (what party_find_name does)
#   hash     hash the text, walk the slots from its home slot, and compare a key only where the stored hash matches
# The COUNTS are exact and always the same. The TIMES are one run on one machine: they vary, and only their ratio means anything.
# Build: make    Run: ./bench      (the lines that contain "took" or "faster" are the timings)
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "hash.inc"

.equ NAMES, 5000
.equ LOOKUPS, 5000
.equ REPEAT, 200                    # the hash lookups are repeated so that there is something to time
.equ ENTRY, 33

.data
defstr m_head1, " names, "
defstr m_head2, " lookups\n"
defstr m_lin, "linear search:  examined "
defstr m_lin2, " names in all\n"
defstr m_hash, "hash index:    read "
defstr m_hash2, " slots and compared "
defstr m_hash3, " keys; the stored hash matched a different key "
defstr m_hash4, " times\n"
defstr m_tlin, "linear search:  one pass of all the lookups took "
defstr m_thash, "hash index:    one pass of all the lookups took "
defstr m_ms, " microseconds (average of "
defstr m_ms2, " passes)\n"
defstr m_ratio1, "the hash index was about "
defstr m_ratio2, " times faster (one run on one machine)\n"
defstr m_nl, "\n"
defstr m_bad, "WRONG ANSWER\n"

.bss
names:  .skip ENTRY * NAMES
h:      .skip hmap_size
ts:     .skip 16
probe:  .skip 40
slots_read: .skip 8
eq_calls: .skip 8
eq_false: .skip 8
examined: .skip 8

.text
now_ns:
    mov   eax, 228
    mov   edi, 1
    lea   rsi, [rip + ts]
    syscall
    mov   rax, [rip + ts]
    imul  rax, rax, 1000000000
    add   rax, [rip + ts + 8]
    ret

# make_name(edi = i, rsi = where to write the text) -> eax = length ("name" and i in decimal)
make_name:
    mov   dword ptr [rsi], 0x656d616e       # "name"
    sub   rsp, 16
    lea   r9, [rsp + 16]
    mov   eax, edi
    mov   ecx, 10
.Lmake_name_digit:
    xor   edx, edx
    div   ecx
    add   dl, '0'
    dec   r9
    mov   [r9], dl
    test  eax, eax
    jnz   .Lmake_name_digit
    lea   rcx, [rsp + 16]
    sub   rcx, r9                   # digits
    lea   rdi, [rsi + 4]
    mov   rsi, r9
    lea   eax, [rcx + 4]            # total length
    push  rax
    cld
    rep movsb
    pop   rax
    add   rsp, 16
    ret

# eq_names(rdi = ctx, esi = row, rdx = key, ecx = length) -> eax = 1 if row's name equals the key
eq_names:
    inc   qword ptr [rip + eq_calls]
    mov   eax, esi
    imul  rax, rax, ENTRY
    lea   r8, [rip + names]
    add   rax, r8
    movzx r8d, byte ptr [rax]
    cmp   r8d, ecx
    jne   .Leq_names_no
    xor   r9d, r9d
.Leq_names_next:
    cmp   r9d, ecx
    jae   .Leq_names_yes
    mov   r10b, [rax + 1 + r9]
    cmp   r10b, [rdx + r9]
    jne   .Leq_names_no
    inc   r9d
    jmp   .Leq_names_next
.Leq_names_yes:
    mov   eax, 1
    ret
.Leq_names_no:
    inc   qword ptr [rip + eq_false]
    xor   eax, eax
    ret

# find_linear(rdi = key, esi = length) -> rax = row or -1; adds the names examined to `examined`
find_linear:
    lea   r8, [rip + names]
    xor   ecx, ecx
.Lfind_linear_next:
    cmp   ecx, NAMES
    jae   .Lfind_linear_none
    inc   qword ptr [rip + examined]
    movzx eax, byte ptr [r8]
    cmp   eax, esi
    jne   .Lfind_linear_skip
    xor   edx, edx
.Lfind_linear_char:
    cmp   edx, esi
    jae   .Lfind_linear_found
    mov   r9b, [r8 + 1 + rdx]
    cmp   r9b, [rdi + rdx]
    jne   .Lfind_linear_skip
    inc   edx
    jmp   .Lfind_linear_char
.Lfind_linear_found:
    mov   eax, ecx
    ret
.Lfind_linear_skip:
    add   r8, ENTRY
    inc   ecx
    jmp   .Lfind_linear_next
.Lfind_linear_none:
    mov   rax, -1
    ret

# one_pass(edi = 0 linear, 1 hash) -> eax = number of wrong answers: look every name up once, in scrambled order
one_pass:
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    sub   rsp, 48                   # [rsp] = a copy of the text
    mov   r14d, edi
    xor   r12d, r12d                # i
    xor   r15d, r15d                # wrong answers
.Lone_pass_next:
    mov   eax, r12d
    imul  eax, eax, 1237            # a multiplier coprime to 5000: visits every name, scrambled
    xor   edx, edx
    mov   ecx, NAMES
    div   ecx
    mov   r13d, edx                 # the row we look for
    mov   edi, r13d
    lea   rsi, [rsp]
    call  make_name
    mov   ebx, eax                  # the text's length
    test  r14d, r14d
    jnz   .Lone_pass_hash
    lea   rdi, [rsp]
    mov   esi, ebx
    call  find_linear
    jmp   .Lone_pass_check
.Lone_pass_hash:
    lea   rdi, [rsp]
    mov   esi, ebx
    call  hash_fnv1a
    mov   rdi, offset h
    mov   esi, eax
    lea   rdx, [rsp]
    mov   ecx, ebx
    call  hmap_find
    add   [rip + slots_read], rdx
.Lone_pass_check:
    cmp   eax, r13d
    je    .Lone_pass_ok
    inc   r15d
.Lone_pass_ok:
    inc   r12d
    cmp   r12d, LOOKUPS
    jb    .Lone_pass_next
    mov   eax, r15d
    add   rsp, 48
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret

_start:
    sub   rsp, 48
    mov   rdi, offset h
    lea   rsi, [rip + eq_names]
    xor   edx, edx
    call  hmap_init
    xor   ebx, ebx
.L_start_build:                     # fill the names column, and index every name
    mov   edi, ebx
    lea   rsi, [rsp]
    call  make_name
    mov   r12d, eax
    mov   eax, ebx
    imul  rax, rax, ENTRY
    lea   rdi, [rip + names]
    add   rdi, rax
    mov   [rdi], r12b               # the length byte
    inc   rdi
    mov   rsi, rsp
    mov   ecx, r12d
    cld
    rep movsb
    lea   rdi, [rsp]
    mov   esi, r12d
    call  hash_fnv1a
    mov   rdi, offset h
    mov   esi, eax
    mov   edx, ebx
    call  hmap_insert
    inc   ebx
    cmp   ebx, NAMES
    jb    .L_start_build
    mov   edi, NAMES
    call  write_num
    say   m_head1
    mov   edi, LOOKUPS
    call  write_num
    say   m_head2
# the counts: one pass of each
    xor   edi, edi
    call  one_pass
    mov   r12d, eax
    mov   edi, 1
    call  one_pass
    add   r12d, eax
    test  r12d, r12d
    jz    .L_start_right
    say   m_bad
.L_start_right:
    say   m_lin
    mov   rax, [rip + examined]
    mov   rdi, rax
    call  write_num64
    say   m_lin2
    say   m_hash
    mov   rax, [rip + slots_read]
    mov   rdi, rax
    call  write_num64
    say   m_hash2
    mov   rax, [rip + eq_calls]
    mov   rdi, rax
    call  write_num64
    say   m_hash3
    mov   rax, [rip + eq_false]
    mov   rdi, rax
    call  write_num64
    say   m_hash4
# the times
    call  now_ns
    mov   r13, rax
    xor   edi, edi
    call  one_pass
    call  now_ns
    sub   rax, r13
    mov   r14, rax                  # nanoseconds for one linear pass
    call  now_ns
    mov   r13, rax
    xor   ebx, ebx
.L_start_time_hash:
    mov   edi, 1
    call  one_pass
    inc   ebx
    cmp   ebx, REPEAT
    jb    .L_start_time_hash
    call  now_ns
    sub   rax, r13
    xor   edx, edx
    mov   ecx, REPEAT
    div   rcx
    mov   r15, rax                  # nanoseconds for one hash pass (the average)
    say   m_tlin
    mov   rax, r14
    xor   edx, edx
    mov   ecx, 1000
    div   rcx
    mov   edi, eax
    call  write_num
    say   m_ms
    mov   edi, 1
    call  write_num
    say   m_ms2
    say   m_thash
    mov   rax, r15
    xor   edx, edx
    mov   ecx, 1000
    div   rcx
    mov   edi, eax
    call  write_num
    say   m_ms
    mov   edi, REPEAT
    call  write_num
    say   m_ms2
    test  r15, r15
    jz    .L_start_done
    mov   rcx, r15
    mov   rax, r14
    xor   edx, edx
    div   rcx                       # linear time / hash time, a whole number
    mov   r12d, eax
    say   m_ratio1
    mov   edi, r12d
    call  write_num
    say   m_ratio2
.L_start_done:
    mov   eax, 60
    xor   edi, edi
    syscall

# write_num64(rdi = number): print a 64-bit unsigned number in decimal
write_num64:
    push  rbp
    mov   rbp, rsp
    sub   rsp, 32
    lea   rsi, [rsp + 32]
    mov   rax, rdi
    mov   ecx, 10
.Lwrite_num64_digit:
    xor   edx, edx
    div   rcx
    add   dl, '0'
    dec   rsi
    mov   [rsi], dl
    test  rax, rax
    jnz   .Lwrite_num64_digit
    lea   rdx, [rsp + 32]
    sub   rdx, rsi
    mov   rdi, rsi
    mov   rsi, rdx
    call  write_buf
    leave
    ret
