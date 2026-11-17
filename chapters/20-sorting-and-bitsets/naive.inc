# naive.inc - the FIRST quicksort anyone writes, kept so that Chapter 20 can show what is wrong with it.
# The pivot is the first element; the partition is Lomuto's (one scan, one boundary); both halves are sorted by recursion.
# On random input it is fine. On input that is already sorted, every partition peels off one element: n(n-1)/2 comparisons,
# and a recursion n calls deep.
.intel_syntax noprefix

.text

# naive_quick(rdi = array, rsi = lo, rdx = hi) -> rax = comparisons: sort array[lo .. hi] (both included)
naive_quick:
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    mov   rbx, rdi
    mov   r12, rsi                  # lo
    mov   r13, rdx                  # hi
    xor   r14d, r14d                # comparisons
    cmp   r12, r13
    jge   .Lnaive_quick_done        # zero or one element: nothing to do
    mov   r15d, [rbx + r12*4]       # the pivot: the first element
    mov   rcx, r12                  # i: the last element known to be smaller than the pivot
    lea   r8, [r12 + 1]             # j: the element being looked at
.Lnaive_quick_scan:
    cmp   r8, r13
    jg    .Lnaive_quick_split
    inc   r14                       # one comparison
    mov   eax, [rbx + r8*4]
    cmp   eax, r15d
    jae   .Lnaive_quick_next        # not smaller than the pivot: leave it on the right
    inc   rcx                       # smaller: it joins the left part (swap it into position i)
    mov   edx, [rbx + rcx*4]
    mov   [rbx + rcx*4], eax
    mov   [rbx + r8*4], edx
.Lnaive_quick_next:
    inc   r8
    jmp   .Lnaive_quick_scan
.Lnaive_quick_split:
    mov   eax, [rbx + rcx*4]        # the pivot goes between the parts
    mov   edx, [rbx + r12*4]
    mov   [rbx + rcx*4], edx
    mov   [rbx + r12*4], eax
    mov   r15, rcx                  # r15 = the pivot's final index
    mov   rdi, rbx
    mov   rsi, r12
    lea   rdx, [r15 - 1]
    call  naive_quick
    add   r14, rax
    mov   rdi, rbx
    lea   rsi, [r15 + 1]
    mov   rdx, r13
    call  naive_quick
    add   r14, rax
.Lnaive_quick_done:
    mov   rax, r14
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret
