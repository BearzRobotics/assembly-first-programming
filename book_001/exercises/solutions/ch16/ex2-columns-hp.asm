# ex2-columns-hp.asm - the OSE party (columns.asm plus the command m: total hit points) stored as COLUMNS (a structure of arrays), with the operations such a party needs.
# A character is not an object here. It is an INDEX: character i is xp[i], hp_max[i], hp_cur[i], level[i].
# Room for 64 characters. Commands, one per line:
#   a XP HP_MAX HP_CUR LEVEL   add a character at the end (the next index)
#   x I                        remove character I by moving the LAST character into its place (order is not kept)
#   h                          heal everyone by 1 hit point, up to hp_max (one pass over two columns)
#   t                          total xp (one pass over one column)
#   m                          total current hit points (one pass over the hp_cur column)
#   p                          print the party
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
defstr m_healed, "healed\n"
defstr m_total, "total xp "
defstr m_totalhp, "total hp "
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
# The last character moves into the hole, in EVERY column; then the count goes down. No sliding, so O(1).
remove_character:
    mov   eax, [rip + count]
    cmp   edi, eax
    jae   .Lremove_character_none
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
    mov   eax, 1
    ret
.Lremove_character_none:
    xor   eax, eax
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

# total_hp() -> eax: the sum of hp_cur (a 2-byte column, so each value is widened with movzx before it is added)
total_hp:
    lea   rdi, [rip + hpcur_col]
    xor   eax, eax
    xor   ecx, ecx
.Ltotal_hp_next:
    cmp   ecx, [rip + count]
    jae   .Ltotal_hp_done
    movzx edx, word ptr [rdi + rcx*2]
    add   eax, edx
    inc   ecx
    jmp   .Ltotal_hp_next
.Ltotal_hp_done:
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
    cmp   bl, 'm'
    je    .L_start_hp
.L_start_with_args:
    cmp   byte ptr [rip + line + 1], ' '    # a command with arguments is its letter, then a space
    jne   .L_start_unknown
    cmp   bl, 'a'
    je    .L_start_add
    cmp   bl, 'x'
    je    .L_start_remove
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
.L_start_hp:
    say   m_totalhp
    call  total_hp
    mov   edi, eax
    call  write_num
    say   m_nl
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
