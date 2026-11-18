# churn.asm - what deletion costs: TOMBSTONES against BACKWARD SHIFT (Chapter 17).
#
# A fixed table of 1024 slots of 32-bit keys, 512 of them live (half full). Then 20000 rounds of churn: delete one random live key,
# insert a brand-new key, and look up one key that is NOT in the table, counting the slots that lookup has to read.
#   MODE=0  deletion leaves a TOMBSTONE (a marker that says "something was here: keep looking"); an insert reuses the first
#           tombstone on its path. A tombstone is "used" like a live key, so when live + tombstones would pass three quarters of
#           the table, the whole table is REBUILT from the live keys (otherwise lookups would have no empty slot to stop at).
#   MODE=1  deletion uses BACKWARD SHIFT (the way lib/hash_functions.inc does it): no markers at all
# A lookup stops at an EMPTY slot. Tombstones are not empty, so as they pile up there are fewer empty slots to stop at.
# Build: make    Run: ./churn_0   ./churn_1
.intel_syntax noprefix

.globl _start
.include "io.inc"

.ifndef MODE
.equ MODE, 0
.endif
.equ SLOTS, 1024
.ifndef LIVE
.equ LIVE, 512                      # live keys: half full (exercise 4 changes this with --defsym LIVE=...)
.endif
.ifndef ROUNDS
.equ ROUNDS, 20000
.endif
.equ EMPTY, 0
.equ TOMB, 1

.data
.if MODE == 0
defstr m_name, "deletion: tombstones\n"
.else
defstr m_name, "deletion: backward shift\n"
.endif
defstr m_live, "live keys:   "
defstr m_tomb, "tombstones:  "
defstr m_empty, "empty slots: "
defstr m_avg, "a lookup of a missing key read on average "
defstr m_max, "the longest one read "
defstr m_rebuilds, "table rebuilds: "
defstr m_slots, " slots\n"
defstr m_dot, "."
defstr m_zero, "0"
defstr m_nl, "\n"

.bss
table:  .skip 4 * SLOTS
live:   .skip 4 * LIVE
rng:    .skip 4
nextkey: .skip 4
longest: .skip 4
used:   .skip 4
rebuilds: .skip 4

.text
# home(edi = key) -> eax = the key's home slot: the top 10 bits of key * 2654435769 (a multiplicative hash)
home:
    imul  eax, edi, 0x9E3779B1
    shr   eax, 22
    ret

# rand() -> eax: a linear congruential generator (the same numbers every run)
rand:
    mov   eax, [rip + rng]
    imul  eax, eax, 1664525
    add   eax, 1013904223
    mov   [rip + rng], eax
    shr   eax, 8
    ret

# fresh() -> eax: a new key, never used before and never one of the missing keys
fresh:
    mov   eax, [rip + nextkey]
    add   dword ptr [rip + nextkey], 7
    ret

# insert(edi = key)
insert:
    push  rbx
    mov   ebx, edi
    call  home
    lea   rsi, [rip + table]
    mov   ecx, -1                   # the first tombstone seen on the way (MODE 0), or -1
.Linsert_probe:
    mov   edx, [rsi + rax*4]
    cmp   edx, EMPTY
    je    .Linsert_place
.if MODE == 0
    cmp   edx, TOMB
    jne   .Linsert_next
    cmp   ecx, -1
    jne   .Linsert_next
    mov   ecx, eax                  # remember the first tombstone
.endif
.Linsert_next:
    inc   eax
    and   eax, SLOTS - 1
    jmp   .Linsert_probe
.Linsert_place:
    cmp   ecx, -1
    je    .Linsert_empty
    mov   eax, ecx                  # reuse the tombstone instead (it was already counted as used)
    jmp   .Linsert_store
.Linsert_empty:
    inc   dword ptr [rip + used]    # an empty slot became used
.Linsert_store:
    mov   [rsi + rax*4], ebx
    pop   rbx
    ret

# delete(edi = key): the key is known to be in the table
delete:
    push  rbx
    mov   ebx, edi
    call  home
    lea   rsi, [rip + table]
.Ldelete_find:
    cmp   [rsi + rax*4], ebx
    je    .Ldelete_found
    inc   eax
    and   eax, SLOTS - 1
    jmp   .Ldelete_find
.Ldelete_found:
.if MODE == 0
    mov   dword ptr [rsi + rax*4], TOMB
.else
    mov   r8d, eax                  # i: the hole
    mov   r9d, eax                  # j: the slot being examined
.Ldelete_scan:
    inc   r9d
    and   r9d, SLOTS - 1
    mov   edi, [rsi + r9*4]
    cmp   edi, EMPTY
    je    .Ldelete_clear
    call  home                      # clobbers eax: edi = the key at j
    mov   edx, r9d
    sub   edx, eax
    and   edx, SLOTS - 1            # how far j is from its home
    mov   ecx, r9d
    sub   ecx, r8d
    and   ecx, SLOTS - 1            # how far j is from the hole
    cmp   edx, ecx
    jb    .Ldelete_scan
    mov   [rsi + r8*4], edi         # move j into the hole
    mov   r8d, r9d
    jmp   .Ldelete_scan
.Ldelete_clear:
    mov   eax, r8d
    mov   dword ptr [rsi + rax*4], EMPTY
.endif
    pop   rbx
    ret

# missing(edi = key that is not in the table) -> eax = how many slots a lookup reads before it can say "not here"
missing:
    call  home
    lea   rsi, [rip + table]
    xor   ecx, ecx
.Lmissing_probe:
    inc   ecx
    cmp   dword ptr [rsi + rax*4], EMPTY
    je    .Lmissing_done
    cmp   ecx, SLOTS
    jae   .Lmissing_done            # read the whole table and found no empty slot: a real table would loop forever
    inc   eax
    and   eax, SLOTS - 1
    jmp   .Lmissing_probe
.Lmissing_done:
    mov   eax, ecx
    ret

# print_two(edi = value times 100): "12.34"
print_two:
    push  rbx
    mov   eax, edi
    xor   edx, edx
    mov   ecx, 100
    div   ecx
    mov   ebx, edx
    mov   edi, eax
    call  write_num
    say   m_dot
    cmp   ebx, 10
    jae   .Lprint_two_digits
    say   m_zero
.Lprint_two_digits:
    mov   edi, ebx
    call  write_num
    pop   rbx
    ret

# count(edi = the slot value to count) -> eax
count:
    lea   rsi, [rip + table]
    xor   eax, eax
    xor   ecx, ecx
.Lcount_next:
    cmp   [rsi + rcx*4], edi
    jne   .Lcount_skip
    inc   eax
.Lcount_skip:
    inc   ecx
    cmp   ecx, SLOTS
    jb    .Lcount_next
    ret

# rebuild(): MODE 0 only. Clear the table and insert the live keys again: every tombstone is gone.
rebuild:
    push  rbx
    inc   dword ptr [rip + rebuilds]
    lea   rdi, [rip + table]
    mov   ecx, SLOTS
    xor   eax, eax
    cld
    rep stosd
    mov   dword ptr [rip + used], 0
    xor   ebx, ebx
.Lrebuild_next:
    lea   rcx, [rip + live]
    mov   edi, [rcx + rbx*4]
    test  edi, edi
    jz    .Lrebuild_skip            # (the slot of the key that was just deleted)
    call  insert
.Lrebuild_skip:
    inc   ebx
    cmp   ebx, LIVE
    jb    .Lrebuild_next
    pop   rbx
    ret

_start:
    mov   dword ptr [rip + rng], 12345
    mov   dword ptr [rip + nextkey], 2
    xor   ebx, ebx
.L_start_fill:                      # 512 live keys
    call  fresh
    lea   rcx, [rip + live]
    mov   [rcx + rbx*4], eax
    mov   edi, eax
    call  insert
    inc   ebx
    cmp   ebx, LIVE
    jb    .L_start_fill
    xor   r13d, r13d                # the total of slots read by the missing-key lookups
    xor   ebx, ebx
.L_start_churn:                     # delete a random live key, insert a new one, look up a key that is not there
    call  rand
    xor   edx, edx
    mov   ecx, LIVE
    div   ecx                       # a random position 0 .. LIVE - 1
    mov   r12d, edx
    lea   rcx, [rip + live]
    mov   edi, [rcx + r12*4]
    call  delete
.if MODE == 0
    cmp   dword ptr [rip + used], SLOTS * 3 / 4
    jb    .L_start_room
    lea   rcx, [rip + live]
    mov   dword ptr [rcx + r12*4], 0    # (the deleted key is gone from the live list: rebuild only the others)
    call  rebuild
.L_start_room:
.endif
    call  fresh
    lea   rcx, [rip + live]
    mov   [rcx + r12*4], eax
    mov   edi, eax
    call  insert
    lea   edi, [rbx*8 + 1000000000]  # keys from 1,000,000,000 up were never inserted
    call  missing
    add   r13d, eax
    cmp   eax, [rip + longest]
    jbe   .L_start_next
    mov   [rip + longest], eax
.L_start_next:
    inc   ebx
    cmp   ebx, ROUNDS
    jb    .L_start_churn
    mov   edi, TOMB
    call  count
    mov   r14d, eax                 # tombstones
    mov   edi, EMPTY
    call  count
    mov   r15d, eax                 # empty slots
    say   m_name
    say   m_live
    mov   edi, SLOTS
    sub   edi, r14d
    sub   edi, r15d
    call  write_num
    say   m_nl
    say   m_tomb
    mov   edi, r14d
    call  write_num
    say   m_nl
    say   m_empty
    mov   edi, r15d
    call  write_num
    say   m_nl
    say   m_avg
    mov   eax, r13d
    imul  eax, eax, 100
    xor   edx, edx
    mov   ecx, ROUNDS
    div   ecx
    mov   edi, eax
    call  print_two
    say   m_slots
    say   m_max
    mov   edi, [rip + longest]
    call  write_num
    say   m_slots
    say   m_rebuilds
    mov   edi, [rip + rebuilds]
    call  write_num
    say   m_nl
    mov   eax, 60
    xor   edi, edi
    syscall
