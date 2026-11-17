# hash_test.asm - tests for the hash function and the hash index (lib/hash_functions.inc). Prints "ok" or "FAIL" for each promise.
# The table is only an INDEX: it maps a hash to a row number, and `eq_dwords` (below) tells it whether row r really holds
# a key. Here the "data" is an array of dwords, `vals`, and row r's key is vals[r].
# Build: make    Run: ./hash_test
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "hash.inc"

.data
defstr ok_text, "ok    "
defstr bad_text, "FAIL  "
defstr t1, "FNV-1a of \"\", \"a\", \"foobar\" are the published values 811c9dc5, e40c292c, bf9cf968\n"
defstr t2, "the folding hash treats Zenobar and zENOBAR as the same, but '@' and a backquote as different\n"
defstr t3, "100 rows inserted: every one is found at its own row, an absent key gives -1, count 100, 256 slots\n"
defstr t4, "a new table has 16 slots after 12 inserts and 32 after the 13th (three quarters full)\n"
defstr t5, "200 inserts, with all the growing, never called the key comparison (growth uses the stored hashes)\n"
defstr t6, "after removing every even row of 200: the odd rows are found, the even rows are gone, count 100\n"
defstr t7, "hash = key AND 7 (8 distinct hashes): 60 rows still all found (the eq function tells them apart)\n"
defstr t8, "...and after removing every third row, the rest are still found and the removed ones are gone\n"
defstr t9, "retarget moves one entry to a new row, and refuses an entry that is not there\n"
defstr t10, "shift +1 from row 5 moves rows 5.. up by one and leaves rows 0-4 alone; shift -1 undoes it\n"
defstr t11, "three rows with the same key: find answers the first in probe order, find_min the lowest row\n"
defstr t12, "the displacement histogram adds up to the count; with 8 hashes the largest displacement is at least 7\n"
defstr t13, "clear empties the table but keeps its storage; entries can be inserted again\n"
defstr t14, "free gives the storage back; the table is empty, find says -1, and it can be used again\n"

.bss
h:        .skip hmap_size
vals:     .skip 4 * 4096            # row -> key value
alive:    .skip 4096                # 1 if the row is still in the table
keybuf:   .skip 8
n_rows:   .skip 4
eq_calls: .skip 4
mode:     .skip 4                   # 0: a good hash of the value, 1: the value AND 7 (many collisions)
hist:     .skip 64
fbuf:     .skip 16

.text
# report(eax = pass flag, rdi = text, esi = length)
report:
    push  r12
    push  r13
    mov   r12, rdi
    mov   r13d, esi
    test  eax, eax
    jz    .Lreport_bad
    say   ok_text
    jmp   .Lreport_rest
.Lreport_bad:
    say   bad_text
.Lreport_rest:
    mov   rdi, r12
    mov   esi, r13d
    call  write_buf
    pop   r13
    pop   r12
    ret

.macro result name
    mov   rdi, offset \name
    mov   esi, offset \name\()_len
    call  report
.endm

# eq_dwords(rdi = ctx (unused), esi = row, rdx = key, ecx = length) -> eax = 1 if vals[row] equals the key's dword
eq_dwords:
    inc   dword ptr [rip + eq_calls]
    lea   rax, [rip + vals]
    mov   eax, [rax + rsi*4]
    cmp   eax, [rdx]
    sete  al
    movzx eax, al
    ret

# hash_of(edi = value) -> eax
hash_of:
    cmp   dword ptr [rip + mode], 0
    jne   .Lhash_of_weak
    imul  eax, edi, 0x9E3779B1      # multiply by an odd constant that spreads the bits
    shr   eax, 7
    xor   eax, edi
    imul  eax, eax, 0x85EBCA6B
    ret
.Lhash_of_weak:
    mov   eax, edi
    and   eax, 7
    ret

# reset(edi = mode): an empty table and no rows
reset:
    push  rbx
    mov   ebx, edi
    mov   rdi, offset h
    call  hmap_free
    mov   rdi, offset h
    lea   rsi, [rip + eq_dwords]
    xor   edx, edx
    call  hmap_init
    mov   [rip + mode], ebx
    mov   dword ptr [rip + n_rows], 0
    mov   dword ptr [rip + eq_calls], 0
    pop   rbx
    ret

# put(edi = value) -> eax = 1 if inserted: the value becomes the next row
put:
    push  rbx
    push  r12
    push  r13
    mov   r12d, edi
    mov   ebx, [rip + n_rows]
    lea   rax, [rip + vals]
    mov   [rax + rbx*4], r12d
    lea   rax, [rip + alive]
    mov   byte ptr [rax + rbx], 1
    inc   dword ptr [rip + n_rows]
    mov   edi, r12d
    call  hash_of
    mov   rdi, offset h
    mov   esi, eax
    mov   edx, ebx
    call  hmap_insert
    pop   r13
    pop   r12
    pop   rbx
    ret

# get(edi = value) -> rax = row or -1
get:
    push  rbx
    mov   ebx, edi
    mov   [rip + keybuf], ebx
    call  hash_of
    mov   rdi, offset h
    mov   esi, eax
    lea   rdx, [rip + keybuf]
    mov   ecx, 4
    call  hmap_find
    pop   rbx
    ret

# all_ok() -> eax = 1 if every live row is found at its own row and every dead row's value is absent
# (values are distinct in the tests that use it, except where noted)
all_ok:
    push  rbx
    push  r12
    push  r13
    xor   ebx, ebx
    mov   r12d, 1
.Lall_ok_next:
    cmp   ebx, [rip + n_rows]
    jae   .Lall_ok_done
    lea   rax, [rip + vals]
    mov   edi, [rax + rbx*4]
    call  get
    lea   rcx, [rip + alive]
    cmp   byte ptr [rcx + rbx], 0
    je    .Lall_ok_dead
    cmp   rax, rbx
    je    .Lall_ok_step
    xor   r12d, r12d
    jmp   .Lall_ok_step
.Lall_ok_dead:
    cmp   rax, -1
    je    .Lall_ok_step
    xor   r12d, r12d
.Lall_ok_step:
    inc   ebx
    jmp   .Lall_ok_next
.Lall_ok_done:
    mov   eax, r12d
    pop   r13
    pop   r12
    pop   rbx
    ret

# drop(edi = row): remove the row's entry from the table and mark it dead
drop:
    push  rbx
    mov   ebx, edi
    lea   rax, [rip + vals]
    mov   edi, [rax + rbx*4]
    call  hash_of
    mov   rdi, offset h
    mov   esi, eax
    mov   edx, ebx
    call  hmap_remove
    lea   rcx, [rip + alive]
    mov   byte ptr [rcx + rbx], 0
    pop   rbx
    ret

_start:
# t1
    mov   r12d, 1
    lea   rdi, [rip + fbuf]
    xor   esi, esi
    call  hash_fnv1a
    cmp   eax, 0x811c9dc5
    je    1f
    xor   r12d, r12d
1:  mov   byte ptr [rip + fbuf], 'a'
    lea   rdi, [rip + fbuf]
    mov   esi, 1
    call  hash_fnv1a
    cmp   eax, 0xe40c292c
    je    2f
    xor   r12d, r12d
2:  mov   byte ptr [rip + fbuf + 0], 'f'
    mov   byte ptr [rip + fbuf + 1], 'o'
    mov   byte ptr [rip + fbuf + 2], 'o'
    mov   byte ptr [rip + fbuf + 3], 'b'
    mov   byte ptr [rip + fbuf + 4], 'a'
    mov   byte ptr [rip + fbuf + 5], 'r'
    lea   rdi, [rip + fbuf]
    mov   esi, 6
    call  hash_fnv1a
    cmp   eax, 0xbf9cf968
    je    3f
    xor   r12d, r12d
3:  mov   eax, r12d
    result t1
# t2
    mov   r12d, 1
    lea   rdi, [rip + zen1]
    mov   esi, 7
    call  hash_fnv1a_fold
    mov   r13d, eax
    lea   rdi, [rip + zen2]
    mov   esi, 7
    call  hash_fnv1a_fold
    cmp   eax, r13d
    je    4f
    xor   r12d, r12d
4:  lea   rdi, [rip + at_sign]
    mov   esi, 1
    call  hash_fnv1a_fold
    mov   r13d, eax
    lea   rdi, [rip + backquote]
    mov   esi, 1
    call  hash_fnv1a_fold
    cmp   eax, r13d
    jne   5f
    xor   r12d, r12d
5:  mov   eax, r12d
    result t2
# t3, t4, t5: a good hash
    xor   edi, edi
    call  reset
    xor   ebx, ebx
.L_start_t3_fill:
    lea   edi, [rbx*4 + 1000]       # distinct values 1000, 1004, ...
    call  put
    inc   ebx
    cmp   ebx, 100
    jb    .L_start_t3_fill
    call  all_ok
    mov   r12d, eax
    mov   edi, 5
    call  get
    cmp   rax, -1
    je    6f
    xor   r12d, r12d
6:  cmp   dword ptr [rip + h + hmap.count], 100
    je    7f
    xor   r12d, r12d
7:  cmp   dword ptr [rip + h + hmap.mask], 255
    je    8f
    xor   r12d, r12d
8:  mov   eax, r12d
    result t3
# t4: a fresh table, watch the number of slots
    xor   edi, edi
    call  reset
    xor   ebx, ebx
.L_start_t4_fill:
    lea   edi, [rbx*4 + 1000]
    call  put
    inc   ebx
    cmp   ebx, 12
    jb    .L_start_t4_fill
    mov   r12d, 1
    cmp   dword ptr [rip + h + hmap.mask], 15
    je    9f
    xor   r12d, r12d
9:  lea   edi, [rbx*4 + 1000]
    call  put
    cmp   dword ptr [rip + h + hmap.mask], 31
    je    10f
    xor   r12d, r12d
10: mov   eax, r12d
    result t4
# t5: 200 inserts, no key comparison at all
    xor   edi, edi
    call  reset
    xor   ebx, ebx
.L_start_t5_fill:
    lea   edi, [rbx*4 + 1000]
    call  put
    inc   ebx
    cmp   ebx, 200
    jb    .L_start_t5_fill
    xor   eax, eax
    cmp   dword ptr [rip + eq_calls], 0
    sete  al
    result t5
# t6: remove the even rows of those 200
    xor   ebx, ebx
.L_start_t6_drop:
    mov   edi, ebx
    call  drop
    add   ebx, 2
    cmp   ebx, 200
    jb    .L_start_t6_drop
    call  all_ok
    mov   r12d, eax
    cmp   dword ptr [rip + h + hmap.count], 100
    je    11f
    xor   r12d, r12d
11: mov   eax, r12d
    result t6
# t7: terrible hash
    mov   edi, 1
    call  reset
    xor   ebx, ebx
.L_start_t7_fill:
    lea   edi, [rbx*4 + 1000]
    call  put
    inc   ebx
    cmp   ebx, 60
    jb    .L_start_t7_fill
    call  all_ok
    result t7
# t12 needs this table: the histogram
    mov   rdi, offset h
    lea   rsi, [rip + hist]
    call  hmap_displacements
    mov   r13d, eax                 # largest displacement
    xor   ecx, ecx
    xor   edx, edx
    lea   rsi, [rip + hist]
.L_start_t12_sum:
    add   edx, [rsi + rcx*4]
    inc   ecx
    cmp   ecx, 16
    jb    .L_start_t12_sum
    mov   r12d, 1
    cmp   edx, 60
    je    12f
    xor   r12d, r12d
12: cmp   r13d, 7
    jae   13f
    xor   r12d, r12d
13: mov   [rip + t12_flag], r12d
# t8: remove every third
    xor   ebx, ebx
.L_start_t8_drop:
    mov   edi, ebx
    call  drop
    add   ebx, 3
    cmp   ebx, 60
    jb    .L_start_t8_drop
    call  all_ok
    result t8
# t9: retarget
    xor   edi, edi
    call  reset
    mov   edi, 500
    call  put
    mov   edi, 600
    call  put
    mov   edi, 600
    call  hash_of
    mov   r12d, eax                 # hash of 600
    mov   rdi, offset h
    mov   esi, r12d
    mov   edx, 1
    xor   ecx, ecx
    call  hmap_retarget             # row 1 becomes row 0
    mov   r13d, eax
    lea   rax, [rip + vals]
    mov   dword ptr [rax], 600      # (the caller's data moved too: row 0 now holds 600)
    mov   edi, 600
    call  get
    cmp   rax, 0
    jne   14f
    cmp   r13d, 1
    jne   14f
    mov   rdi, offset h
    mov   esi, r12d
    mov   edx, 7                    # there is no entry (hash, row 7)
    mov   ecx, 3
    call  hmap_retarget
    test  eax, eax
    jnz   14f
    mov   eax, 1
    jmp   15f
14: xor   eax, eax
15: result t9
# t10: shift
    xor   edi, edi
    call  reset
    xor   ebx, ebx
.L_start_t10_fill:
    lea   edi, [rbx*4 + 1000]
    call  put
    inc   ebx
    cmp   ebx, 10
    jb    .L_start_t10_fill
    mov   rdi, offset h
    mov   esi, 5
    mov   edx, 1
    call  hmap_shift                # the index now says "one higher" ...
    lea   rsi, [rip + vals]         # ... so the caller's data must slide up too (rows 5..9 move to 6..10)
    mov   ecx, 9
.L_start_t10_up:
    mov   eax, [rsi + rcx*4]
    mov   [rsi + rcx*4 + 4], eax
    dec   ecx
    cmp   ecx, 5
    jge   .L_start_t10_up
    mov   r12d, 1
    mov   edi, 1004                 # row 1: untouched
    call  get
    cmp   rax, 1
    je    16f
    xor   r12d, r12d
16: mov   edi, 1016                 # row 4: untouched
    call  get
    cmp   rax, 4
    je    17f
    xor   r12d, r12d
17: mov   edi, 1020                 # row 5 became 6
    call  get
    cmp   rax, 6
    je    18f
    xor   r12d, r12d
18: mov   edi, 1036                 # row 9 became 10
    call  get
    cmp   rax, 10
    je    19f
    xor   r12d, r12d
19: mov   rdi, offset h
    mov   esi, 6
    mov   edx, -1
    call  hmap_shift
    lea   rsi, [rip + vals]         # and the data slides back down (rows 6..10 move to 5..9)
    mov   ecx, 6
.L_start_t10_down:
    mov   eax, [rsi + rcx*4]
    mov   [rsi + rcx*4 - 4], eax
    inc   ecx
    cmp   ecx, 10
    jle   .L_start_t10_down
    mov   edi, 1020
    call  get
    cmp   rax, 5
    je    20f
    xor   r12d, r12d
20: mov   eax, r12d
    result t10
# t11: three rows with the same key
    xor   edi, edi
    call  reset
    lea   rax, [rip + vals]
    mov   dword ptr [rax + 5*4], 777
    mov   dword ptr [rax + 2*4], 777
    mov   dword ptr [rax + 9*4], 777
    mov   edi, 777
    call  hash_of
    mov   r12d, eax
    mov   rdi, offset h
    mov   esi, r12d
    mov   edx, 5
    call  hmap_insert
    mov   rdi, offset h
    mov   esi, r12d
    mov   edx, 2
    call  hmap_insert
    mov   rdi, offset h
    mov   esi, r12d
    mov   edx, 9
    call  hmap_insert
    mov   dword ptr [rip + keybuf], 777
    mov   rdi, offset h
    mov   esi, r12d
    lea   rdx, [rip + keybuf]
    mov   ecx, 4
    call  hmap_find
    mov   r13, rax
    mov   rdi, offset h
    mov   esi, r12d
    lea   rdx, [rip + keybuf]
    mov   ecx, 4
    call  hmap_find_min
    xor   r8d, r8d
    cmp   r13, 5
    jne   21f
    cmp   rax, 2
    jne   21f
    mov   r8d, 1
21: mov   eax, r8d
    result t11
# t12: computed above, from the table of t7
    mov   eax, [rip + t12_flag]
    result t12
# t13: clear
    xor   edi, edi
    call  reset
    xor   ebx, ebx
.L_start_t13_fill:
    lea   edi, [rbx*4 + 1000]
    call  put
    inc   ebx
    cmp   ebx, 20
    jb    .L_start_t13_fill
    mov   rdi, offset h
    call  hmap_clear
    mov   r12d, 1
    cmp   dword ptr [rip + h + hmap.count], 0
    je    22f
    xor   r12d, r12d
22: mov   edi, 1000
    call  get
    cmp   rax, -1
    je    23f
    xor   r12d, r12d
23: mov   dword ptr [rip + n_rows], 0
    xor   ebx, ebx
.L_start_t13_again:
    lea   edi, [rbx*4 + 1000]
    call  put
    inc   ebx
    cmp   ebx, 20
    jb    .L_start_t13_again
    call  all_ok
    and   r12d, eax
    mov   eax, r12d
    result t13
# t14: free
    mov   rdi, offset h
    call  hmap_free
    mov   r12d, 1
    cmp   dword ptr [rip + h + hmap.count], 0
    je    24f
    xor   r12d, r12d
24: cmp   qword ptr [rip + h + hmap.slots], 0
    je    25f
    xor   r12d, r12d
25: mov   edi, 1000
    call  get
    cmp   rax, -1
    je    26f
    xor   r12d, r12d
26: mov   dword ptr [rip + n_rows], 0
    mov   edi, 1000
    call  put
    test  eax, eax
    jnz   27f
    xor   r12d, r12d
27: mov   edi, 1000
    call  get
    cmp   rax, 0
    je    28f
    xor   r12d, r12d
28: mov   eax, r12d
    result t14
    mov   eax, 60
    xor   edi, edi
    syscall

.section .rodata
zen1: .ascii "Zenobar"
zen2: .ascii "zENOBAR"
at_sign: .ascii "@"
backquote: .ascii "`"
.data
t12_flag: .long 0
