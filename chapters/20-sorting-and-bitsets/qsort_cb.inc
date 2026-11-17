# qsort_cb.inc - the SAME quicksort as lib/sort_functions.inc (median of three, insertion sort for ranges of
# QUICK_CUTOFF or fewer), but every comparison is a CALL through a function pointer, the way C's qsort works.
# It makes exactly the same comparisons in the same order, so only the cost of calling differs.
#
#   qsort_cb(rdi = array of 32-bit numbers, esi = n, rdx = cmp) -> rax = comparisons
#   cmp(rdi = address of one element, rsi = address of another) -> eax negative, 0, or positive
#   cmp_u32_ptr is a ready-made comparison for unsigned 32-bit numbers.
.intel_syntax noprefix

.text

# cmp_u32_ptr(rdi = &a, rsi = &b) -> eax = -1, 0, +1
cmp_u32_ptr:
    mov   ecx, [rdi]
    xor   eax, eax
    cmp   ecx, [rsi]
    seta  al
    sbb   eax, 0
    ret

# CMPCALL ia, ib: eax = cmp(&array[ia], &array[ib]); array is in rbx and the callback in rbp
.macro CMPCALL ia, ib
    lea   rdi, [rbx + \ia*4]
    lea   rsi, [rbx + \ib*4]
    call  rbp
.endm

# SWAP ia, ib: exchange array[ia] and array[ib] (uses eax and edx)
.macro SWAP ia, ib
    mov   eax, [rbx + \ia*4]
    mov   edx, [rbx + \ib*4]
    mov   [rbx + \ia*4], edx
    mov   [rbx + \ib*4], eax
.endm

# insertion_cb(rdi = array, rsi = n, rdx = cmp) -> rax = comparisons
insertion_cb:
    push  rbx
    push  rbp
    push  r12
    push  r13
    push  r14
    push  r15
    sub   rsp, 8                    # [rsp] = the element being placed
    mov   rbx, rdi
    mov   r13, rsi                  # n
    mov   rbp, rdx
    xor   r14d, r14d
    mov   r12d, 1                   # i
.Linsertion_cb_outer:
    cmp   r12, r13
    jae   .Linsertion_cb_done
    mov   eax, [rbx + r12*4]
    mov   [rsp], eax                # the key, in memory so that its address can be passed
    mov   r15, r12                  # j
.Linsertion_cb_inner:
    test  r15, r15
    jz    .Linsertion_cb_place
    inc   r14
    lea   rdi, [rbx + r15*4 - 4]
    mov   rsi, rsp
    call  rbp
    test  eax, eax
    jle   .Linsertion_cb_place      # the left neighbour is not larger: stop
    mov   eax, [rbx + r15*4 - 4]
    mov   [rbx + r15*4], eax
    dec   r15
    jmp   .Linsertion_cb_inner
.Linsertion_cb_place:
    mov   eax, [rsp]
    mov   [rbx + r15*4], eax
    inc   r12
    jmp   .Linsertion_cb_outer
.Linsertion_cb_done:
    mov   rax, r14
    add   rsp, 8
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbp
    pop   rbx
    ret

# qsort_cb(rdi = array, esi = n, rdx = cmp) -> rax = comparisons
qsort_cb:
    mov   rcx, rdx                  # the callback
    mov   edx, esi
    dec   rdx                       # hi = n - 1
    xor   esi, esi                  # lo = 0
    jmp   qsort_cb_range

# qsort_cb_range(rdi = array, rsi = lo, rdx = hi, rcx = cmp) -> rax = comparisons
qsort_cb_range:
    push  rbx
    push  rbp
    push  r12
    push  r13
    push  r14
    push  r15
    sub   rsp, 8                    # [rsp] = j, the right-hand scan index
    mov   rbx, rdi
    mov   r12, rsi                  # lo
    mov   r13, rdx                  # hi
    mov   rbp, rcx                  # the callback
    xor   r14d, r14d                # comparisons
.Lqsort_cb_loop:
    mov   rax, r13
    sub   rax, r12
    inc   rax
    cmp   rax, QUICK_CUTOFF
    jle   .Lqsort_cb_small
    lea   r15, [r12 + r13]
    shr   r15, 1                    # mid
    inc   r14
    CMPCALL r15, r12
    test  eax, eax
    jns   .Lqsort_cb_m1
    SWAP  r15, r12
.Lqsort_cb_m1:
    inc   r14
    CMPCALL r13, r12
    test  eax, eax
    jns   .Lqsort_cb_m2
    SWAP  r13, r12
.Lqsort_cb_m2:
    inc   r14
    CMPCALL r13, r15
    test  eax, eax
    jns   .Lqsort_cb_m3
    SWAP  r13, r15
.Lqsort_cb_m3:
    lea   r8, [r13 - 1]
    SWAP  r15, r8                   # park the pivot at hi - 1
    mov   r15, r12                  # i
    lea   rax, [r13 - 1]
    mov   [rsp], rax                # j
.Lqsort_cb_part:
.Lqsort_cb_scan_i:
    inc   r15
    inc   r14
    lea   rdi, [rbx + r15*4]
    lea   rsi, [rbx + r13*4 - 4]    # the pivot
    call  rbp
    test  eax, eax
    js    .Lqsort_cb_scan_i
.Lqsort_cb_scan_j:
    dec   qword ptr [rsp]
    inc   r14
    mov   rax, [rsp]
    lea   rdi, [rbx + r13*4 - 4]    # the pivot
    lea   rsi, [rbx + rax*4]
    call  rbp
    test  eax, eax
    js    .Lqsort_cb_scan_j
    mov   r8, [rsp]
    cmp   r15, r8
    jge   .Lqsort_cb_placed
    SWAP  r15, r8
    jmp   .Lqsort_cb_part
.Lqsort_cb_placed:
    lea   r8, [r13 - 1]
    SWAP  r15, r8
    mov   rax, r15
    sub   rax, r12
    mov   rdx, r13
    sub   rdx, r15
    cmp   rax, rdx
    jg    .Lqsort_cb_right_first
    mov   rdi, rbx
    mov   rsi, r12
    lea   rdx, [r15 - 1]
    mov   rcx, rbp
    call  qsort_cb_range
    add   r14, rax
    lea   r12, [r15 + 1]
    jmp   .Lqsort_cb_loop
.Lqsort_cb_right_first:
    mov   rdi, rbx
    lea   rsi, [r15 + 1]
    mov   rdx, r13
    mov   rcx, rbp
    call  qsort_cb_range
    add   r14, rax
    lea   r13, [r15 - 1]
    jmp   .Lqsort_cb_loop
.Lqsort_cb_small:
    cmp   rax, 2
    jl    .Lqsort_cb_done
    lea   rdi, [rbx + r12*4]
    mov   rsi, rax
    mov   rdx, rbp
    call  insertion_cb
    add   r14, rax
.Lqsort_cb_done:
    mov   rax, r14
    add   rsp, 8
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbp
    pop   rbx
    ret
