# challenge-poison.asm - columns.asm plus POISON: a character is poisoned by being IN A LIST, not by a flag in its record.
# A character is not an object here. It is an INDEX: character i is xp[i], hp_max[i], hp_cur[i], level[i].
# Room for 64 characters. Commands, one per line:
#   a XP HP_MAX HP_CUR LEVEL   add a character at the end (the next index)
#   x I                        remove character I by moving the LAST character into its place (order is not kept)
#   h                          heal everyone by 1 hit point, up to hp_max (one pass over two columns)
#   t                          total xp (one pass over one column)
#   s I                        poison character I (its index goes on the poison list)
#   k                          one tick of poison: every poisoned character loses 1 hit point (never below 0)
#   p                          print the party (poisoned characters are marked)
# Removal moves the last character into the hole, so ITS INDEX CHANGES: the poison list must be told.
# Build: make columns    Run: printf 'a 100 8 5 1\na 250 12 12 2\np\nh\nt\n' | ./columns
.intel_syntax noprefix

.globl _start
.include "io.inc"

.equ CAPACITY, 64
.equ XP_MAX, 16777215               # 2^24 - 1: so that the total of 64 characters fits in 32 bits
.equ HP_MAX_LIMIT, 65535            # a column of 2-byte values
.equ LEVEL_LIMIT, 255               # a column of 1-byte values

.data
defstr m_added, "added as index "
defstr m_full, "party is full\n"
defstr m_removed, "removed index "
defstr m_noidx, "no such index\n"
defstr m_poisoned, "poisoned index "
defstr m_already, "already poisoned\n"
defstr m_ticked, "ticked "
defstr m_mark, " poisoned"
defstr m_healed, "healed\n"
defstr m_total, "total xp "
defstr m_colon, ": xp "
defstr m_hp, " hp "
defstr m_slash, "/"
defstr m_level, " level "
defstr m_empty, "the party is empty\n"
defstr m_badvals, "bad values\n"
defstr m_bad, "unknown command\n"
defstr m_nl, "\n"

.bss
.balign 16
xp_col:    .skip 4 * CAPACITY       # the columns: one array per field
hpmax_col: .skip 2 * CAPACITY
hpcur_col: .skip 2 * CAPACITY
level_col: .skip CAPACITY
count:     .skip 4                  # how many characters there are (the same for every column)
pois:      .skip CAPACITY           # the poison list: the indexes of the poisoned characters, in no particular order
pcount:    .skip 4                  # how many are on it
line:      .skip 128
fields:    .skip 16                 # the four numbers of an "a" command

.text
# next_num: read the next space-separated unsigned number from the line.
#   in/out: r12 = cursor, r13 = end of the line (kept in these two registers by _start)
#   returns eax = value, edx = status (0 = ok; the same codes as parse_uint, 1 = missing)
next_num:
.Lnext_num_skip:
    cmp   r12, r13
    jae   .Lnext_num_missing
    cmp   byte ptr [r12], ' '
    jne   .Lnext_num_word
    inc   r12
    jmp   .Lnext_num_skip
.Lnext_num_missing:
    xor   eax, eax
    mov   edx, 1
    ret
.Lnext_num_word:
    mov   rdi, r12                  # the word starts here ...
.Lnext_num_scan:
    cmp   r12, r13
    jae   .Lnext_num_parse
    cmp   byte ptr [r12], ' '
    je    .Lnext_num_parse
    inc   r12
    jmp   .Lnext_num_scan
.Lnext_num_parse:
    mov   rsi, r12                  # ... and ends here
    sub   rsi, rdi
    jmp   parse_uint                # parse_uint returns to our caller

# find_poison(edi = index) -> eax = its position on the poison list, or -1
find_poison:
    lea   r8, [rip + pois]
    xor   eax, eax
.Lfind_poison_next:
    cmp   eax, [rip + pcount]
    jae   .Lfind_poison_none
    cmp   dil, [r8 + rax]
    je    .Lfind_poison_found
    inc   eax
    jmp   .Lfind_poison_next
.Lfind_poison_none:
    mov   eax, -1
.Lfind_poison_found:
    ret

# unpoison(edi = index): take the index off the list, if it is there (the last entry moves into its place)
unpoison:
    call  find_poison
    test  eax, eax
    js    .Lunpoison_done
    mov   ecx, [rip + pcount]
    dec   ecx
    mov   [rip + pcount], ecx
    lea   r8, [rip + pois]
    movzx edx, byte ptr [r8 + rcx]
    mov   [r8 + rax], dl
.Lunpoison_done:
    ret

# retarget(edi = old index, esi = new index): if `old` is on the list, it is now called `new`
retarget:
    mov   r9d, esi
    call  find_poison
    test  eax, eax
    js    .Lretarget_done
    lea   r8, [rip + pois]
    mov   [r8 + rax], r9b
.Lretarget_done:
    ret

# tick_poison() -> eax = how many characters are poisoned. Visits ONLY the poisoned ones.
tick_poison:
    lea   r8, [rip + pois]
    lea   r9, [rip + hpcur_col]
    xor   ecx, ecx
.Ltick_poison_next:
    cmp   ecx, [rip + pcount]
    jae   .Ltick_poison_done
    movzx edx, byte ptr [r8 + rcx]  # the poisoned character's index
    cmp   word ptr [r9 + rdx*2], 0
    je    .Ltick_poison_dead
    dec   word ptr [r9 + rdx*2]
.Ltick_poison_dead:
    inc   ecx
    jmp   .Ltick_poison_next
.Ltick_poison_done:
    mov   eax, [rip + pcount]
    ret

# add_character(edi = xp, esi = hp_max, edx = hp_cur, ecx = level) -> eax = its index, or -1 if the party is full
add_character:
    mov   eax, [rip + count]
    cmp   eax, offset CAPACITY
    jae   .Ladd_character_full
    lea   r8, [rip + xp_col]
    mov   [r8 + rax*4], edi
    lea   r8, [rip + hpmax_col]
    mov   [r8 + rax*2], si
    lea   r8, [rip + hpcur_col]
    mov   [r8 + rax*2], dx
    lea   r8, [rip + level_col]
    mov   [r8 + rax], cl
    inc   dword ptr [rip + count]
    ret
.Ladd_character_full:
    mov   eax, -1
    ret

# remove_character(edi = index) -> eax = 1, or 0 if there is no such character.
# 1. the removed character leaves the poison list; 2. the LAST character is about to be called `index`, so if it is on the
# list its entry changes from `last` to `index`; 3. the columns are updated.
remove_character:
    mov   eax, [rip + count]
    cmp   edi, eax
    jae   .Lremove_character_none
    push  rbx
    push  r15
    mov   ebx, edi                  # ebx = the index being removed
    lea   r15d, [rax - 1]           # r15d = the last index
    call  unpoison
    cmp   ebx, r15d
    je    .Lremove_character_list_ok
    mov   edi, r15d
    mov   esi, ebx
    call  retarget
.Lremove_character_list_ok:
    mov   edi, ebx
    call  remove_columns
    pop   r15
    pop   rbx
    mov   eax, 1
    ret
.Lremove_character_none:
    xor   eax, eax
    ret

# remove_columns(edi = index): move the last character into the hole, in EVERY column, then lower the count.
remove_columns:
    mov   eax, [rip + count]
    dec   eax                       # eax = the index of the last character
    mov   [rip + count], eax
    lea   r8, [rip + xp_col]
    mov   ecx, [r8 + rax*4]
    mov   [r8 + rdi*4], ecx
    lea   r8, [rip + hpmax_col]
    movzx ecx, word ptr [r8 + rax*2]
    mov   [r8 + rdi*2], cx
    lea   r8, [rip + hpcur_col]
    movzx ecx, word ptr [r8 + rax*2]
    mov   [r8 + rdi*2], cx
    lea   r8, [rip + level_col]
    movzx ecx, byte ptr [r8 + rax]
    mov   [r8 + rdi], cl
    ret

# heal_all(): hp_cur += 1 wherever hp_cur < hp_max. Two columns, nothing else is read.
heal_all:
    lea   rdi, [rip + hpcur_col]
    lea   rsi, [rip + hpmax_col]
    xor   ecx, ecx
.Lheal_all_next:
    cmp   ecx, [rip + count]
    jae   .Lheal_all_done
    movzx eax, word ptr [rdi + rcx*2]
    cmp   ax, [rsi + rcx*2]
    jae   .Lheal_all_full
    inc   eax
    mov   [rdi + rcx*2], ax
.Lheal_all_full:
    inc   ecx
    jmp   .Lheal_all_next
.Lheal_all_done:
    ret

# total_xp() -> eax
total_xp:
    lea   rdi, [rip + xp_col]
    xor   eax, eax
    xor   ecx, ecx
.Ltotal_xp_next:
    cmp   ecx, [rip + count]
    jae   .Ltotal_xp_done
    add   eax, [rdi + rcx*4]
    inc   ecx
    jmp   .Ltotal_xp_next
.Ltotal_xp_done:
    ret

print_party:
    push  rbx
    cmp   dword ptr [rip + count], 0
    jne   .Lprint_party_some
    say   m_empty
    pop   rbx
    ret
.Lprint_party_some:
    xor   ebx, ebx
.Lprint_party_next:
    mov   edi, ebx
    call  write_num
    say   m_colon
    lea   rax, [rip + xp_col]
    mov   edi, [rax + rbx*4]
    call  write_num
    say   m_hp
    lea   rax, [rip + hpcur_col]
    movzx edi, word ptr [rax + rbx*2]
    call  write_num
    say   m_slash
    lea   rax, [rip + hpmax_col]
    movzx edi, word ptr [rax + rbx*2]
    call  write_num
    say   m_level
    lea   rax, [rip + level_col]
    movzx edi, byte ptr [rax + rbx]
    call  write_num
    mov   edi, ebx
    call  find_poison
    test  eax, eax
    js    .Lprint_party_healthy
    say   m_mark
.Lprint_party_healthy:
    say   m_nl
    inc   ebx
    cmp   ebx, [rip + count]
    jb    .Lprint_party_next
    pop   rbx
    ret

_start:
.L_start_read:
    lea   rdi, [rip + line]
    mov   esi, 128
    call  read_line
    cmp   rax, -1
    je    .L_start_exit
    test  rax, rax
    jz    .L_start_unknown
    lea   r12, [rip + line + 1]     # r12 = cursor (just after the command letter), r13 = end of the line
    lea   r13, [rip + line]
    add   r13, rax
    movzx ebx, byte ptr [rip + line]
    cmp   rax, 1
    jne   .L_start_with_args        # a command with no arguments is exactly one letter
    cmp   bl, 'h'
    je    .L_start_heal
    cmp   bl, 't'
    je    .L_start_total
    cmp   bl, 'p'
    je    .L_start_print
    cmp   bl, 'k'
    je    .L_start_tick
.L_start_with_args:
    cmp   byte ptr [rip + line + 1], ' '    # a command with arguments is its letter, then a space
    jne   .L_start_unknown
    cmp   bl, 'a'
    je    .L_start_add
    cmp   bl, 'x'
    je    .L_start_remove
    cmp   bl, 's'
    je    .L_start_poison
    jmp   .L_start_unknown

.L_start_heal:
    call  heal_all
    say   m_healed
    jmp   .L_start_read
.L_start_total:
    say   m_total
    call  total_xp
    mov   edi, eax
    call  write_num
    say   m_nl
    jmp   .L_start_read
.L_start_print:
    call  print_party
    jmp   .L_start_read
.L_start_tick:
    call  tick_poison
    mov   r14d, eax
    say   m_ticked
    mov   edi, r14d
    call  write_num
    say   m_nl
    jmp   .L_start_read
.L_start_poison:                    # s I
    call  next_num
    test  edx, edx
    jnz   .L_start_unknown
    mov   r14d, eax
    call  next_num
    cmp   edx, 1
    jne   .L_start_unknown
    cmp   r14d, [rip + count]
    jae   .L_start_no_index
    mov   edi, r14d
    call  find_poison
    test  eax, eax
    jns   .L_start_already
    mov   eax, [rip + pcount]
    lea   r8, [rip + pois]
    mov   [r8 + rax], r14b
    inc   dword ptr [rip + pcount]
    say   m_poisoned
    mov   edi, r14d
    call  write_num
    say   m_nl
    jmp   .L_start_read
.L_start_already:
    say   m_already
    jmp   .L_start_read

.L_start_remove:                    # x I
    call  next_num
    test  edx, edx
    jnz   .L_start_unknown
    mov   r14d, eax
    call  next_num                  # nothing may follow the index: a missing number (status 1) is what we want
    cmp   edx, 1
    jne   .L_start_unknown
    mov   edi, r14d
    call  remove_character
    test  eax, eax
    jz    .L_start_no_index
    say   m_removed
    mov   edi, r14d
    call  write_num
    say   m_nl
    jmp   .L_start_read
.L_start_no_index:
    say   m_noidx
    jmp   .L_start_read

.L_start_add:                       # a XP HP_MAX HP_CUR LEVEL
    xor   r14d, r14d                # r14 = how many numbers have been read
.L_start_add_field:
    call  next_num
    test  edx, edx
    jnz   .L_start_unknown
    lea   rdx, [rip + fields]
    mov   [rdx + r14*4], eax
    inc   r14d
    cmp   r14d, 4
    jb    .L_start_add_field
    call  next_num                  # a fifth number is an error
    cmp   edx, 1
    jne   .L_start_unknown
    lea   r8, [rip + fields]
    mov   edi, [r8]                 # xp
    mov   esi, [r8 + 4]             # hp_max
    mov   edx, [r8 + 8]             # hp_cur
    mov   ecx, [r8 + 12]            # level
    cmp   edi, offset XP_MAX
    ja    .L_start_bad_values
    cmp   esi, offset HP_MAX_LIMIT
    ja    .L_start_bad_values
    cmp   edx, esi                  # hp_cur may not exceed hp_max
    ja    .L_start_bad_values
    test  ecx, ecx
    jz    .L_start_bad_values       # level 0 does not exist
    cmp   ecx, offset LEVEL_LIMIT
    ja    .L_start_bad_values
    call  add_character
    cmp   eax, -1
    je    .L_start_full
    mov   r14d, eax
    say   m_added
    mov   edi, r14d
    call  write_num
    say   m_nl
    jmp   .L_start_read
.L_start_full:
    say   m_full
    jmp   .L_start_read
.L_start_bad_values:
    say   m_badvals
    jmp   .L_start_read
.L_start_unknown:
    say   m_bad
    jmp   .L_start_read
.L_start_exit:
    mov   eax, 60
    xor   edi, edi
    syscall
