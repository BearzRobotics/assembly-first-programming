# ex4-pq_functions_max.inc - Chapter 18, guided exercise 4: lib/pq_functions.inc turned into a MAX-heap.
# The LARGEST (priority, payload) comes out first. Exactly three comparisons were flipped (marked FLIPPED below); everything
# else, including the shape of the heap and the index arithmetic, is unchanged. pq_heapsort_desc now sorts ASCENDING,
# because it leaves the heap's root (here the largest) at the end.
# Original header follows. pq_functions.inc - a priority queue: a BINARY MIN-HEAP in an array (Chapter 18).
#
# A pq is a vec (Chapter 15) of 8-byte elements. An element is two 32-bit numbers:
#
#     pq.payload  offset 0   4 bytes   what the item IS (an index, an id: whatever the caller wants back)
#     pq.prio     offset 4   4 bytes   what decides the order: SMALLER comes out first
#
# The processor reads those eight bytes as ONE 64-bit number whose high half is the priority (x86 is little-endian, Chapter 3).
# The heap compares whole 64-bit numbers, unsigned. So the order is "smaller priority first, and for equal priorities
# smaller payload first": ties are broken the same way every time, with no extra code.
#
# THE HEAP SHAPE. The array is a complete binary tree written level by level. The links are ARITHMETIC (Chapter 16: an index,
# not a pointer):
#
#     parent of i     (i - 1) / 2          children of i     2i + 1  and  2i + 2
#
# THE HEAP RULE. Every element is <= both its children. So element 0, the root, is the smallest of all. Nothing more is
# promised: the two subtrees are not ordered against each other. That is why the structure is cheap to keep.
#
# Both repairs move a "hole" instead of swapping: pick the element up, slide others into the hole, drop it in its place.
#     sift-up(i)    the element at i is too small for its place: move parents down until its parent is <= it
#     sift-down(i)  the element at i is too big: move the smaller child up until both children are >= it
# pq_cmps counts every comparison of two elements, so the chapter can show what a push or a pop costs.
#
# THE RULES:
#   * Every function takes the pq in rdi (pq_sift_up, pq_sift_down, pq_heapify, and pq_heapsort_desc take a raw array).
#   * pq_push and pq_load can run out of memory: they return 0 and leave the queue as it was.
#   * pq_pop copies the smallest element out (to a place the caller gives, or nowhere) and returns 0 if the queue is empty.
# System V AMD64 convention; results in rax / eax. The sift functions and pq_heapify are leaf functions.

.intel_syntax noprefix

.equ pq.payload, 0
.equ pq.prio, 4
.equ pq_elem, 8

.bss
        .balign 8
pq_cmps: .skip 8                    # comparisons of two elements since the program started (the chapter prints it)

.text

# pq_init(rdi = pq*)
pq_init:
    mov   esi, offset pq_elem
    jmp   vec_init

# pq_free(rdi = pq*)
pq_free:
    jmp   vec_free

# pq_len(rdi = pq*) -> eax = number of elements
pq_len:
    mov   eax, [rdi + vec.len]
    ret

# pq_sift_up(rdi = array, esi = index of an element that may be smaller than its parent)
pq_sift_up:
    mov   esi, esi                  # zero-extend the index
    mov   rax, [rdi + rsi*8]        # the element being moved up
.Lpq_sift_up_loop:
    test  esi, esi
    jz    .Lpq_sift_up_place        # reached the root
    lea   ecx, [rsi - 1]
    shr   ecx, 1                    # the parent: (i - 1) / 2
    mov   rdx, [rdi + rcx*8]
    inc   qword ptr [rip + pq_cmps]
    cmp   rdx, rax
    jae   .Lpq_sift_up_place        # FLIPPED: parent >= element: the heap rule holds here
    mov   [rdi + rsi*8], rdx        # parent comes down into the hole
    mov   esi, ecx                  # the hole moves up
    jmp   .Lpq_sift_up_loop
.Lpq_sift_up_place:
    mov   [rdi + rsi*8], rax
    ret

# pq_sift_down(rdi = array, esi = number of elements, edx = index of an element that may be larger than a child)
pq_sift_down:
    mov   edx, edx
    mov   esi, esi
    mov   rax, [rdi + rdx*8]        # the element being moved down
.Lpq_sift_down_loop:
    lea   ecx, [rdx*2 + 1]          # left child
    cmp   ecx, esi
    jae   .Lpq_sift_down_place      # no children: done
    lea   r8d, [rcx + 1]            # right child
    cmp   r8d, esi
    jae   .Lpq_sift_down_one        # only a left child
    mov   r9, [rdi + rcx*8]
    inc   qword ptr [rip + pq_cmps]
    cmp   [rdi + r8*8], r9
    jbe   .Lpq_sift_down_one        # FLIPPED: right <= left: the left child is the larger
    mov   ecx, r8d                  # the right child is the smaller
.Lpq_sift_down_one:
    mov   r9, [rdi + rcx*8]         # the smaller child
    inc   qword ptr [rip + pq_cmps]
    cmp   rax, r9
    jae   .Lpq_sift_down_place      # FLIPPED: element >= larger child: the heap rule holds here
    mov   [rdi + rdx*8], r9         # the child comes up into the hole
    mov   edx, ecx                  # the hole moves down
    jmp   .Lpq_sift_down_loop
.Lpq_sift_down_place:
    mov   [rdi + rdx*8], rax
    ret

# pq_push(rdi = pq*, esi = priority, edx = payload) -> eax = 1, or 0 if memory ran out (the queue is unchanged)
pq_push:
    push  rbx
    sub   rsp, 16                   # [rsp] = the new element, built here
    mov   rbx, rdi
    mov   eax, esi
    shl   rax, 32                   # priority in the high half
    mov   edx, edx
    or    rax, rdx                  # payload in the low half
    mov   [rsp], rax
    mov   rsi, rsp
    call  vec_push                  # append at the end: the shape stays complete
    test  rax, rax
    jz    .Lpq_push_fail
    mov   rdi, [rbx + vec.data]     # (vec_push may have moved the storage: read it again)
    mov   esi, [rbx + vec.len]
    dec   esi                       # the new element's index
    call  pq_sift_up                # ... and repair the heap rule on the path to the root
    mov   eax, 1
    jmp   .Lpq_push_out
.Lpq_push_fail:
    xor   eax, eax
.Lpq_push_out:
    add   rsp, 16
    pop   rbx
    ret

# pq_pop(rdi = pq*, rsi = where to copy the smallest element (8 bytes), or 0) -> eax = 1, or 0 if the queue is empty
pq_pop:
    push  rbx
    push  r12
    sub   rsp, 8
    mov   rbx, rdi
    mov   r12, rsi
    mov   ecx, [rbx + vec.len]
    test  ecx, ecx
    jz    .Lpq_pop_empty
    mov   rdx, [rbx + vec.data]
    test  r12, r12
    jz    .Lpq_pop_discard
    mov   rax, [rdx]                # the root: the smallest
    mov   [r12], rax
.Lpq_pop_discard:
    dec   ecx
    mov   [rbx + vec.len], ecx      # one shorter; ecx = index of the old last element
    mov   rax, [rdx + rcx*8]
    mov   [rdx], rax                # the last element takes the root's place ...
    mov   rdi, rdx
    mov   esi, ecx                  # (the new length)
    xor   edx, edx
    call  pq_sift_down              # ... and sinks to where it belongs
    mov   eax, 1
    jmp   .Lpq_pop_out
.Lpq_pop_empty:
    xor   eax, eax
.Lpq_pop_out:
    add   rsp, 8
    pop   r12
    pop   rbx
    ret

# pq_peek(rdi = pq*) -> rax = address of the smallest element, or 0 if the queue is empty
pq_peek:
    xor   eax, eax
    cmp   dword ptr [rdi + vec.len], 0
    je    .Lpq_peek_out
    mov   rax, [rdi + vec.data]
.Lpq_peek_out:
    ret

# pq_heapify(rdi = array, esi = number of elements): turn ANY array of elements into a heap, in O(n)
# The leaves (the second half of the array) are heaps already; sift down every parent, from the last one back to the root.
pq_heapify:
    push  rbx
    push  r12
    push  r13
    mov   rbx, rdi
    mov   r12d, esi
    mov   r13d, esi
    shr   r13d, 1                   # the number of parents: n / 2
.Lpq_heapify_next:
    test  r13d, r13d
    jz    .Lpq_heapify_done
    dec   r13d
    mov   rdi, rbx
    mov   esi, r12d
    mov   edx, r13d
    call  pq_sift_down
    jmp   .Lpq_heapify_next
.Lpq_heapify_done:
    pop   r13
    pop   r12
    pop   rbx
    ret

# pq_load(rdi = pq*, rsi = array of elements, edx = how many) -> eax = 1, or 0 if memory ran out (the queue is then empty)
# Replaces the contents with a COPY of the array, then heapifies: building a heap of n elements costs O(n), not n pushes.
pq_load:
    push  rbx
    push  r12
    push  r13
    mov   rbx, rdi
    mov   r12, rsi
    mov   r13d, edx
    mov   dword ptr [rbx + vec.len], 0
.Lpq_load_next:
    test  r13d, r13d
    jz    .Lpq_load_build
    mov   rdi, rbx
    mov   rsi, r12
    call  vec_push                  # a plain append: the heap rule is restored once, below
    test  rax, rax
    jz    .Lpq_load_fail
    add   r12, 8
    dec   r13d
    jmp   .Lpq_load_next
.Lpq_load_build:
    mov   rdi, [rbx + vec.data]
    mov   esi, [rbx + vec.len]
    call  pq_heapify
    mov   eax, 1
    jmp   .Lpq_load_out
.Lpq_load_fail:
    mov   dword ptr [rbx + vec.len], 0
    xor   eax, eax
.Lpq_load_out:
    pop   r13
    pop   r12
    pop   rbx
    ret

# pq_heapsort_desc(rdi = array of elements, esi = how many): sort IN PLACE, largest first, with no extra memory
# Heapify, then n - 1 times: swap the root (the smallest of what is left) with the last element of the heap, shrink
# the heap by one, and sift the new root down. The smallest values pile up at the end, so the array ends up DESCENDING.
pq_heapsort_desc:
    push  rbx
    push  r12
    mov   rbx, rdi
    mov   r12d, esi
    sub   rsp, 8
    call  pq_heapify                # (rdi, esi are still the arguments)
.Lpq_heapsort_next:
    cmp   r12d, 1
    jbe   .Lpq_heapsort_done
    dec   r12d                      # the heap now has r12 elements; index r12 is the last of the old heap
    mov   rax, [rbx]
    mov   rdx, [rbx + r12*8]
    mov   [rbx + r12*8], rax        # the smallest goes to its final place at the end
    mov   [rbx], rdx
    mov   rdi, rbx
    mov   esi, r12d
    xor   edx, edx
    call  pq_sift_down
    jmp   .Lpq_heapsort_next
.Lpq_heapsort_done:
    add   rsp, 8
    pop   r12
    pop   rbx
    ret
