# bits.asm - drive lib/bitset.inc from typed commands (Chapter 20). Three bitsets, A, B and C. One command per line:
#   p S b      push the bit b (0 or 1) on the end of S          s S i   set bit i        c S i   clear bit i
#   g S i      toggle bit i (the old value is printed)           t S i   test bit i       k S     count the 1 bits
#   n S i      the first 1 bit at or after i                     i S i b insert the bit b at index i, later bits move up
#   d S i      delete bit i, later bits move down                w S     write S as a row of 0s and 1s
#   o          C = A or B       x   C = A and B       m   C = A and not B     (A and B must have the same length)
# Build: make     Run: printf 'p A 1\np A 0\nw A\n' | ./bits
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "bitset.inc"
.include "numbers.inc"

.data
defstr m_ok, "ok\n"
defstr m_bad_index, "bad index\n"
defstr m_bad_bit, "bad bit\n"
defstr m_bad_set, "unknown set\n"
defstr m_bad_number, "bad number\n"
defstr m_unknown, "unknown command\n"
defstr m_differ, "lengths differ\n"
defstr m_old, "old "
defstr m_past, "past the end\n"
defstr m_bit, "bit "
defstr m_next, "next "
defstr m_none, "none\n"
defstr m_count, "count "
defstr m_removed, "removed "
defstr m_len, " len "
defstr m_cnt, " count "
defstr m_bits, " bits "
defstr m_dash, "-"
defstr m_zero, "0"
defstr m_one, "1"
defstr m_nl, "\n"
defstr m_nomem, "out of memory\n"
names: .ascii "ABC"

.bss
line:  .skip 4096
sets:  .skip 3 * bitset_size        # A, B, C

.text

# set_address(bl = the set's letter) -> rax = address of the bitset, or 0
set_address:
    movzx eax, bl
    sub   eax, 'A'
    cmp   eax, 2
    ja    .Lset_address_none
    shl   eax, 4                    # * bitset_size (16)
    lea   rcx, [rip + sets]
    add   rax, rcx
    ret
.Lset_address_none:
    xor   eax, eax
    ret

# print_number(eax) with a label already written; prints the number and a newline
print_num_nl:
    mov   edi, eax
    call  write_num
    say   m_nl
    ret

# write_set(rdi = bitset*, bl = letter): "A len 10 count 3 bits 0110000001"
write_set:
    push  rbx
    push  r12
    push  r13
    mov   r12, rdi
    lea   rdi, [rip + line + 8]     # (any scratch byte will do for the letter: write it from a one-byte buffer)
    mov   [rdi], bl
    mov   esi, 1
    call  write_buf
    say   m_len
    mov   edi, [r12 + bitset.len]
    call  write_num
    say   m_cnt
    mov   rdi, r12
    call  bitset_count
    mov   edi, eax
    call  write_num
    say   m_bits
    cmp   dword ptr [r12 + bitset.len], 0
    jne   .Lwrite_set_bits
    say   m_dash
    jmp   .Lwrite_set_end
.Lwrite_set_bits:
    xor   r13d, r13d
.Lwrite_set_next:
    cmp   r13d, [r12 + bitset.len]
    jae   .Lwrite_set_end
    mov   rdi, r12
    mov   esi, r13d
    call  bitset_test
    test  eax, eax
    jnz   .Lwrite_set_one
    say   m_zero
    jmp   .Lwrite_set_advance
.Lwrite_set_one:
    say   m_one
.Lwrite_set_advance:
    inc   r13d
    jmp   .Lwrite_set_next
.Lwrite_set_end:
    say   m_nl
    pop   r13
    pop   r12
    pop   rbx
    ret

# combine(r15d = 0 or, 1 and, 2 andnot): C = A op B
combine:
    push  rbx
    push  r12
    sub   rsp, 8
    lea   rbx, [rip + sets]         # rbx = A; B is at +16, C at +32
    mov   eax, [rbx + bitset.len]
    cmp   eax, [rbx + 16 + bitset.len]
    jne   .Lcombine_differ
    lea   rdi, [rbx + 32]
    call  bitset_free               # make C a fresh set of the same length, all zero
    mov   r12d, [rbx + bitset.len]
.Lcombine_fill:
    test  r12d, r12d
    jz    .Lcombine_filled
    lea   rdi, [rbx + 32]
    xor   esi, esi
    call  bitset_push
    test  eax, eax
    jz    .Lcombine_nomem
    dec   r12d
    jmp   .Lcombine_fill
.Lcombine_filled:
    lea   rdi, [rbx + 32]
    mov   rsi, rbx
    lea   rdx, [rbx + 16]
    cmp   r15d, 1
    ja    .Lcombine_andnot
    je    .Lcombine_and
    call  bitset_or
    jmp   .Lcombine_ok
.Lcombine_and:
    call  bitset_and
    jmp   .Lcombine_ok
.Lcombine_andnot:
    call  bitset_andnot
.Lcombine_ok:
    say   m_ok
    add   rsp, 8
    pop   r12
    pop   rbx
    ret
.Lcombine_differ:
    say   m_differ
    add   rsp, 8
    pop   r12
    pop   rbx
    ret
.Lcombine_nomem:
    say   m_nomem
    add   rsp, 8
    pop   r12
    pop   rbx
    ret

_start:
    lea   rbx, [rip + sets]
    mov   rdi, rbx
    call  bitset_init
    lea   rdi, [rbx + 16]
    call  bitset_init
    lea   rdi, [rbx + 32]
    call  bitset_init
.L_start_loop:
    lea   rdi, [rip + line]
    mov   esi, 4096
    call  read_line
    cmp   rax, -1
    je    .L_start_exit
    test  rax, rax
    jz    .L_start_loop
    mov   r13, rax                  # r13 = the line's length
    movzx r12d, byte ptr [rip + line]   # r12 = the command letter
    cmp   r12b, 'o'
    je    .L_start_or
    cmp   r12b, 'x'
    je    .L_start_and
    cmp   r12b, 'm'
    je    .L_start_andnot
    cmp   r13, 3
    jb    .L_start_unknown_set
    movzx ebx, byte ptr [rip + line + 2]   # bl = the set's letter
    call  set_address
    test  rax, rax
    jz    .L_start_unknown_set
    mov   r14, rax                  # r14 = the bitset
    lea   rdi, [rip + line + 4]     # the numbers after "X S "
    mov   rsi, r13
    sub   rsi, 4
    jae   .L_start_have_numbers
    xor   esi, esi
    lea   rdi, [rip + line]
.L_start_have_numbers:
    call  parse_numbers
    test  eax, eax
    js    .L_start_bad_number
    mov   r15d, eax                 # r15 = how many numbers
    mov   eax, [rip + nums]         # (the first, second, third number, or whatever was left over from before)
    mov   ecx, [rip + nums + 4]
    cmp   r12b, 'p'
    je    .L_start_push
    cmp   r12b, 's'
    je    .L_start_set
    cmp   r12b, 'c'
    je    .L_start_clear
    cmp   r12b, 'g'
    je    .L_start_toggle
    cmp   r12b, 't'
    je    .L_start_test
    cmp   r12b, 'k'
    je    .L_start_count
    cmp   r12b, 'n'
    je    .L_start_next
    cmp   r12b, 'i'
    je    .L_start_insert
    cmp   r12b, 'd'
    je    .L_start_delete
    cmp   r12b, 'w'
    je    .L_start_write
.L_start_unknown:
    say   m_unknown
    jmp   .L_start_loop
.L_start_unknown_set:
    say   m_bad_set
    jmp   .L_start_loop
.L_start_bad_number:
    say   m_bad_number
    jmp   .L_start_loop
.L_start_or:
    xor   r15d, r15d
    call  combine
    jmp   .L_start_loop
.L_start_and:
    mov   r15d, 1
    call  combine
    jmp   .L_start_loop
.L_start_andnot:
    mov   r15d, 2
    call  combine
    jmp   .L_start_loop

.L_start_push:
    cmp   r15d, 1
    jb    .L_start_bad_number
    cmp   eax, 1
    ja    .L_start_bad_bit
    mov   rdi, r14
    mov   esi, eax
    call  bitset_push
    jmp   .L_start_ok_or_nomem
.L_start_bad_bit:
    say   m_bad_bit
    jmp   .L_start_loop
.L_start_ok_or_nomem:
    test  eax, eax
    jz    .L_start_nomem
    say   m_ok
    jmp   .L_start_loop
.L_start_nomem:
    say   m_nomem
    jmp   .L_start_loop

.L_start_set:
    cmp   r15d, 1
    jb    .L_start_bad_number
    mov   rdi, r14
    mov   esi, eax
    call  bitset_set
    jmp   .L_start_old
.L_start_clear:
    cmp   r15d, 1
    jb    .L_start_bad_number
    mov   rdi, r14
    mov   esi, eax
    call  bitset_clear
    jmp   .L_start_old
.L_start_toggle:
    cmp   r15d, 1
    jb    .L_start_bad_number
    mov   rdi, r14
    mov   esi, eax
    call  bitset_toggle
.L_start_old:
    cmp   eax, -1
    je    .L_start_past
    mov   ebx, eax
    say   m_old
    mov   eax, ebx
    call  print_num_nl
    jmp   .L_start_loop
.L_start_past:
    say   m_past
    jmp   .L_start_loop

.L_start_test:
    cmp   r15d, 1
    jb    .L_start_bad_number
    mov   rdi, r14
    mov   esi, eax
    call  bitset_test
    mov   ebx, eax
    say   m_bit
    mov   eax, ebx
    call  print_num_nl
    jmp   .L_start_loop

.L_start_count:
    mov   rdi, r14
    call  bitset_count
    mov   ebx, eax
    say   m_count
    mov   eax, ebx
    call  print_num_nl
    jmp   .L_start_loop

.L_start_next:
    cmp   r15d, 1
    jb    .L_start_bad_number
    mov   rdi, r14
    mov   esi, eax
    call  bitset_next
    cmp   eax, -1
    je    .L_start_next_none
    mov   ebx, eax
    say   m_next
    mov   eax, ebx
    call  print_num_nl
    jmp   .L_start_loop
.L_start_next_none:
    say   m_next
    say   m_none
    jmp   .L_start_loop

.L_start_insert:
    cmp   r15d, 2
    jb    .L_start_bad_number
    cmp   ecx, 1
    ja    .L_start_bad_bit
    mov   rdi, r14
    mov   esi, eax
    mov   edx, ecx
    call  bitset_insert_at
    test  eax, eax
    jz    .L_start_insert_failed
    say   m_ok
    jmp   .L_start_loop
.L_start_insert_failed:
    say   m_bad_index
    jmp   .L_start_loop

.L_start_delete:
    cmp   r15d, 1
    jb    .L_start_bad_number
    mov   rdi, r14
    mov   esi, eax
    call  bitset_remove_at
    cmp   eax, -1
    je    .L_start_delete_bad
    mov   ebx, eax
    say   m_removed
    mov   eax, ebx
    call  print_num_nl
    jmp   .L_start_loop
.L_start_delete_bad:
    say   m_bad_index
    jmp   .L_start_loop

.L_start_write:
    mov   rdi, r14
    call  write_set
    jmp   .L_start_loop

.L_start_exit:
    mov   eax, 60
    xor   edi, edi
    syscall
