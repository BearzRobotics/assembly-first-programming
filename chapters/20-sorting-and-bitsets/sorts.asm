# sorts.asm - run Chapter 20's sorting and searching routines on numbers typed in, and report the comparisons.
# One command per line, a letter then numbers separated by spaces:
#   i N...   insertion sort            q N...   quicksort (median of three, library)    n N...   naive quicksort (first pivot)
#   k N...   quicksort through a callback (qsort_cb)
#   m N...   argsort by merge sort: prints the ORDER (the indexes), not the numbers
#   c N...   counting argsort (every number must be 0..255): prints the order
#   h N...   counting sort of bytes (every number 0..255): prints the numbers sorted
#   l K N... lower_bound and upper_bound of K in the (sorted) numbers N...
# Build: make     Run: printf 'q 5 1 4 2 8\n' | ./sorts
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "sort.inc"
.include "naive.inc"
.include "qsort_cb.inc"
.include "numbers.inc"

.data
defstr m_sorted, "sorted:"
defstr m_order, "order:"
defstr m_compares, "compares: "
defstr m_lower, "lower: "
defstr m_upper, "upper: "
defstr m_probes, " (probes "
defstr m_close, ")\n"
defstr m_space, " "
defstr m_nl, "\n"
defstr m_unknown, "unknown command\n"
defstr m_bad, "bad number\n"
defstr m_big, "a number above 255\n"
defstr m_many, "too many numbers\n"

.bss
line:    .skip 65536
idx:     .skip 4 * MAXN
scratch: .skip 4 * MAXN
bytes:   .skip MAXN

.text

# print_list(rdi = label, rsi = label length, rdx = array of 32-bit numbers, ecx = how many)
print_list:
    push  rbx
    push  r12
    push  r13
    mov   rbx, rdx
    mov   r12d, ecx
    xor   r13d, r13d
    call  write_buf
.Lprint_list_next:
    cmp   r13d, r12d
    jae   .Lprint_list_done
    say   m_space
    mov   edi, [rbx + r13*4]
    call  write_num
    inc   r13d
    jmp   .Lprint_list_next
.Lprint_list_done:
    say   m_nl
    pop   r13
    pop   r12
    pop   rbx
    ret

# print_compares(rax = count)
print_compares:
    push  rbx
    mov   rbx, rax
    say   m_compares
    mov   edi, ebx
    call  write_num
    say   m_nl
    pop   rbx
    ret

_start:
.L_start_loop:
    lea   rdi, [rip + line]
    mov   esi, 65536
    call  read_line
    cmp   rax, -1
    je    .L_start_exit
    test  rax, rax
    jz    .L_start_loop             # skip empty lines
    movzx ebx, byte ptr [rip + line]
    lea   rdi, [rip + line + 1]
    lea   rsi, [rax - 1]
    call  parse_numbers
    cmp   eax, -1
    je    .L_start_bad
    cmp   eax, -2
    je    .L_start_many
    mov   r12d, eax                 # r12 = n
    cmp   bl, 'i'
    je    .L_start_insertion
    cmp   bl, 'q'
    je    .L_start_quick
    cmp   bl, 'n'
    je    .L_start_naive
    cmp   bl, 'k'
    je    .L_start_callback
    cmp   bl, 'm'
    je    .L_start_merge
    cmp   bl, 'c'
    je    .L_start_counting_argsort
    cmp   bl, 'h'
    je    .L_start_counting_sort
    cmp   bl, 'l'
    je    .L_start_bounds
    say   m_unknown
    jmp   .L_start_loop
.L_start_bad:
    say   m_bad
    jmp   .L_start_loop
.L_start_many:
    say   m_many
    jmp   .L_start_loop

.L_start_insertion:
    lea   rdi, [rip + nums]
    mov   esi, r12d
    call  insertion_u32
    jmp   .L_start_show_sorted
.L_start_quick:
    lea   rdi, [rip + nums]
    mov   esi, r12d
    call  quick_u32
    jmp   .L_start_show_sorted
.L_start_naive:
    lea   rdi, [rip + nums]
    xor   esi, esi
    lea   rdx, [r12 - 1]
    call  naive_quick
    jmp   .L_start_show_sorted
.L_start_callback:
    lea   rdi, [rip + nums]
    mov   esi, r12d
    lea   rdx, [rip + cmp_u32_ptr]
    call  qsort_cb
.L_start_show_sorted:
    push  rax
    push  rax                       # (two pushes keep the stack 16-byte aligned)
    lea   rdi, [rip + m_sorted]
    mov   esi, offset m_sorted_len
    lea   rdx, [rip + nums]
    mov   ecx, r12d
    call  print_list
    pop   rax
    pop   rax
    call  print_compares
    jmp   .L_start_loop

.L_start_merge:
    lea   rdi, [rip + idx]
    mov   esi, r12d
    lea   rdx, [rip + cmp_col_u32]
    lea   rcx, [rip + nums]
    lea   r8, [rip + scratch]
    call  argsort
    jmp   .L_start_show_order

.L_start_counting_argsort:
    call  fit_bytes
    test  eax, eax
    jz    .L_start_too_big
    lea   rdi, [rip + idx]
    lea   rsi, [rip + bytes]
    mov   edx, r12d
    call  counting_argsort_u8
    xor   eax, eax                  # no comparisons
.L_start_show_order:
    push  rax
    push  rax
    lea   rdi, [rip + m_order]
    mov   esi, offset m_order_len
    lea   rdx, [rip + idx]
    mov   ecx, r12d
    call  print_list
    pop   rax
    pop   rax
    call  print_compares
    jmp   .L_start_loop

.L_start_counting_sort:
    call  fit_bytes
    test  eax, eax
    jz    .L_start_too_big
    lea   rdi, [rip + bytes]
    mov   esi, r12d
    call  counting_sort_u8
    xor   ecx, ecx
.L_start_widen:                     # widen the bytes back into nums so print_list can show them
    cmp   ecx, r12d
    jae   .L_start_widened
    movzx eax, byte ptr [rip + bytes + rcx]
    lea   rdx, [rip + nums]
    mov   [rdx + rcx*4], eax
    inc   ecx
    jmp   .L_start_widen
.L_start_widened:
    xor   eax, eax
    jmp   .L_start_show_sorted
.L_start_too_big:
    say   m_big
    jmp   .L_start_loop

.L_start_bounds:
    test  r12d, r12d
    jz    .L_start_loop
    mov   r13d, [rip + nums]        # r13 = the key (the first number); the sorted array follows it
    lea   r14, [rip + nums + 4]
    lea   r15d, [r12 - 1]           # r15 = n
    say   m_lower
    mov   rdi, r14
    mov   esi, r15d
    mov   edx, r13d
    call  lower_bound_u32
    mov   ebx, edx
    mov   edi, eax
    call  write_num
    say   m_probes
    mov   edi, ebx
    call  write_num
    say   m_close
    say   m_upper
    mov   rdi, r14
    mov   esi, r15d
    mov   edx, r13d
    call  upper_bound_u32
    mov   ebx, edx
    mov   edi, eax
    call  write_num
    say   m_probes
    mov   edi, ebx
    call  write_num
    say   m_close
    jmp   .L_start_loop

.L_start_exit:
    mov   eax, 60
    xor   edi, edi
    syscall

# fit_bytes() -> eax = 1 if every number in nums[0 .. r12-1] is at most 255 (and copies them into `bytes`), else 0
fit_bytes:
    xor   ecx, ecx
    lea   rdx, [rip + nums]
    lea   r8, [rip + bytes]
.Lfit_bytes_next:
    cmp   ecx, r12d
    jae   .Lfit_bytes_ok
    mov   eax, [rdx + rcx*4]
    cmp   eax, 255
    ja    .Lfit_bytes_no
    mov   [r8 + rcx], al
    inc   ecx
    jmp   .Lfit_bytes_next
.Lfit_bytes_ok:
    mov   eax, 1
    ret
.Lfit_bytes_no:
    xor   eax, eax
    ret
