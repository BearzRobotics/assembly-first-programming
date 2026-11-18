# sort_functions.inc - sorting and searching for the OSE character manager (Chapter 20).
#
# Every sort here returns, in rax, HOW MANY COMPARISONS it made (the convention of Chapter 13: cost you can see).
#
#   insertion_u32(rdi = array, esi = n)                        sorts n unsigned 32-bit numbers in place
#   quick_u32(rdi = array, esi = n)                            the same, by quicksort (median of three, insertion sort
#                                                              for ranges of QUICK_CUTOFF elements or fewer)
#   sort_idx(rdi = idx, esi = n, rdx = cmp, rcx = ctx, r8 = scratch)
#                                                              STABLE merge sort of the n indexes in idx, ordered by the
#                                                              comparison callback; scratch has room for n 32-bit numbers
#   argsort(rdi = idx, esi = n, rdx = cmp, rcx = ctx, r8 = scratch)     fills idx with 0..n-1, then sort_idx
#   counting_argsort_u8(rdi = idx, rsi = bytes, edx = n)       STABLE; the keys are one byte each; no comparisons at all
#   count_u8(rdi = bytes, esi = n, rdx = table)                table[v] (256 32-bit numbers) = how many times v occurs
#   counting_sort_u8(rdi = bytes, esi = n)                     sorts bytes in place
#   lower_bound_u32(rdi = sorted array, esi = n, edx = key)    eax = first index whose element is >= key (n if none);
#   upper_bound_u32(...)                                       eax = first index whose element is > key; edx = probes
#
# A CALLBACK for sort_idx is a function  cmp(rdi = ctx, esi = i, edx = j) -> eax  that returns a negative number if
# element i sorts before element j, 0 if they are equal, and a positive number if it sorts after. The sort calls it with
# `call qword ptr [...]`: a call through a pointer, which is how C's qsort and Zig's std.sort work too. Ready-made callbacks:
#   cmp_col_u8, cmp_col_u16, cmp_col_u32    ctx = the address of a column of 1-, 2-, or 4-byte unsigned numbers
#   cmp_name                                 ctx = the address of the name column (length-prefixed entries, NAME_ENTRY
#                                            bytes apart); letters compare without regard to case (A-Z only)
#
# Why indexes? Sorting the INDEXES of a column leaves the data where it is (a "sorted view"): see Chapter 16.
# System V AMD64 calling convention; sizes up to 2^30 elements.

.intel_syntax noprefix

.ifndef NAME_ENTRY
.equ NAME_ENTRY, 33
.endif
.ifndef QUICK_CUTOFF
.equ QUICK_CUTOFF, 12              # at most this many elements: insertion sort. Must be at least 3.
.endif

# SORT_TRACE EVENT: a hook for the tracing programs of Chapter 20. In an ordinary build it is empty.
.ifndef SORT_TRACE_DEFINED
.macro SORT_TRACE event
.endm
.endif

.text

# insertion_u32(rdi = array, esi = n) -> rax = comparisons
# For each element, slide it left past every larger element. Stable: an equal element stops the slide.
insertion_u32:
    xor   eax, eax                  # comparisons
    mov   ecx, 1                    # i: the first element of the unsorted part
.Linsertion_u32_outer:
    cmp   ecx, esi
    jae   .Linsertion_u32_done
    mov   edx, [rdi + rcx*4]        # the element to place
    mov   r8, rcx                   # j: where the hole is
.Linsertion_u32_inner:
    test  r8, r8
    jz    .Linsertion_u32_place     # reached the front: no element to compare with
    mov   r9d, [rdi + r8*4 - 4]
    inc   rax                       # one comparison
    cmp   r9d, edx
    jbe   .Linsertion_u32_place     # the left neighbour is not larger: stop
    mov   [rdi + r8*4], r9d         # slide the neighbour right
    dec   r8
    jmp   .Linsertion_u32_inner
.Linsertion_u32_place:
    mov   [rdi + r8*4], edx
    inc   ecx
    jmp   .Linsertion_u32_outer
.Linsertion_u32_done:
    ret

# quick_u32(rdi = array, esi = n) -> rax = comparisons
quick_u32:
    mov   edx, esi
    dec   rdx                       # hi = n - 1 (-1 for an empty array)
    xor   esi, esi                  # lo = 0
    jmp   quick_range

# quick_range(rdi = array, rsi = lo, rdx = hi) -> rax = comparisons: sort array[lo .. hi], both ends included
# Each round: order the first, middle, and last elements (the MEDIAN OF THREE is the pivot), park the pivot next to the
# end, and walk i up from the left and j down from the right, swapping elements that are on the wrong side. Then put the
# pivot between the two parts. Recurse into the SMALLER part and loop on the larger, so the stack never holds more than
# log2(n) calls (even for inputs that make the parts lopsided).
quick_range:
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    mov   rbx, rdi                  # rbx = array
    mov   r12, rsi                  # r12 = lo
    mov   r13, rdx                  # r13 = hi
    xor   r14d, r14d                # r14 = comparisons
.Lquick_range_loop:
    mov   rax, r13
    sub   rax, r12
    inc   rax                       # the size of the range
    cmp   rax, QUICK_CUTOFF
    jle   .Lquick_range_small
    lea   rcx, [r12 + r13]
    shr   rcx, 1                    # rcx = mid
    mov   eax, [rbx + rcx*4]        # eax = array[mid]
    mov   edx, [rbx + r12*4]        # edx = array[lo]
    inc   r14
    cmp   eax, edx
    jae   .Lquick_range_m1
    mov   [rbx + rcx*4], edx        # array[mid] < array[lo]: swap them
    mov   [rbx + r12*4], eax
    xchg  eax, edx
.Lquick_range_m1:
    mov   esi, [rbx + r13*4]        # esi = array[hi]
    inc   r14
    cmp   esi, edx
    jae   .Lquick_range_m2
    mov   [rbx + r13*4], edx        # array[hi] < array[lo]: swap them
    mov   [rbx + r12*4], esi
    xchg  esi, edx
.Lquick_range_m2:
    inc   r14
    cmp   esi, eax
    jae   .Lquick_range_m3
    mov   [rbx + r13*4], eax        # array[hi] < array[mid]: swap them
    mov   [rbx + rcx*4], esi
    xchg  esi, eax
.Lquick_range_m3:                   # now array[lo] <= array[mid] <= array[hi], and eax is the pivot
    mov   r10d, eax                 # r10d = the pivot value
    lea   r8, [r13 - 1]
    mov   r9d, [rbx + r8*4]
    mov   [rbx + rcx*4], r9d        # park the pivot at hi - 1 (swap with what was there)
    mov   [rbx + r8*4], r10d
    SORT_TRACE 1
    mov   rcx, r12                  # i starts at lo, j at hi - 1 (r8)
.Lquick_range_part:
.Lquick_range_scan_i:
    inc   rcx
    inc   r14
    cmp   [rbx + rcx*4], r10d
    jb    .Lquick_range_scan_i      # array[i] < pivot: keep going right
.Lquick_range_scan_j:
    dec   r8
    inc   r14
    cmp   r10d, [rbx + r8*4]
    jb    .Lquick_range_scan_j      # pivot < array[j]: keep going left
    cmp   rcx, r8
    jge   .Lquick_range_placed      # the scans have crossed
    SORT_TRACE 2
    mov   eax, [rbx + rcx*4]        # both are on the wrong side: swap array[i] and array[j]
    mov   edx, [rbx + r8*4]
    mov   [rbx + rcx*4], edx
    mov   [rbx + r8*4], eax
    jmp   .Lquick_range_part
.Lquick_range_placed:
    lea   r9, [r13 - 1]
    mov   eax, [rbx + rcx*4]        # put the pivot (at hi - 1) where i stopped: it is now in its final place
    mov   edx, [rbx + r9*4]
    mov   [rbx + rcx*4], edx
    mov   [rbx + r9*4], eax
    SORT_TRACE 3
    mov   rax, rcx
    sub   rax, r12                  # size of the left part
    mov   rdx, r13
    sub   rdx, rcx                  # size of the right part
    mov   r15, rcx                  # r15 = the pivot's index
    cmp   rax, rdx
    jg    .Lquick_range_right_first
    mov   rdi, rbx                  # left part is smaller: recurse into it, loop on the right
    mov   rsi, r12
    lea   rdx, [r15 - 1]
    call  quick_range
    add   r14, rax
    lea   r12, [r15 + 1]
    jmp   .Lquick_range_loop
.Lquick_range_right_first:
    mov   rdi, rbx                  # right part is smaller: recurse into it, loop on the left
    lea   rsi, [r15 + 1]
    mov   rdx, r13
    call  quick_range
    add   r14, rax
    lea   r13, [r15 - 1]
    jmp   .Lquick_range_loop
.Lquick_range_small:                # few elements left: insertion sort finishes the job
    cmp   rax, 2
    jl    .Lquick_range_done
    lea   rdi, [rbx + r12*4]
    mov   esi, eax
    call  insertion_u32
    add   r14, rax
.Lquick_range_done:
    mov   rax, r14
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret

# merge_two(rdi = src, rsi = dst, edx = lo, ecx = mid, r8d = hi, r9 = sortctx)
# Merge the sorted runs src[lo .. mid-1] and src[mid .. hi-1] into dst[lo .. hi-1]. sortctx is three 8-byte slots:
# [0] the comparison callback, [8] its ctx, [16] the number of comparisons so far. STABLE: when two elements compare equal
# the one from the LEFT run goes first (the test is "right < left", never "right <= left").
merge_two:
    push  rbx
    push  rbp
    push  r12
    push  r13
    push  r14
    push  r15
    sub   rsp, 8
    mov   rbx, rdi                  # rbx = src
    mov   r12, rsi                  # r12 = dst
    mov   r13d, edx                 # r13 = l: next element of the left run
    mov   r14d, ecx                 # r14 = r: next element of the right run
    mov   [rsp], rcx                # [rsp] = mid
    mov   r15d, r8d                 # r15 = hi
    mov   rbp, r9                   # rbp = sortctx
.Lmerge_two_loop:
    cmp   r13d, [rsp]
    jae   .Lmerge_two_tail          # the left run is used up
    cmp   r14d, r15d
    jae   .Lmerge_two_tail          # the right run is used up
    mov   esi, [rbx + r13*4]        # i = the left run's next index
    mov   edx, [rbx + r14*4]        # j = the right run's next index
    mov   rdi, [rbp + 8]            # ctx
    inc   qword ptr [rbp + 16]
    call  qword ptr [rbp]           # cmp(ctx, i, j)
    lea   ecx, [r13 + r14]
    sub   ecx, [rsp]                # the output position: l + r - mid
    test  eax, eax
    jg    .Lmerge_two_right         # i sorts after j: take j (the right one)
    mov   eax, [rbx + r13*4]        # otherwise take i (the left one: this is what makes the sort stable)
    mov   [r12 + rcx*4], eax
    inc   r13d
    jmp   .Lmerge_two_loop
.Lmerge_two_right:
    mov   eax, [rbx + r14*4]
    mov   [r12 + rcx*4], eax
    inc   r14d
    jmp   .Lmerge_two_loop
.Lmerge_two_tail:                   # one run is empty: copy what is left of the other (one of these loops does nothing)
.Lmerge_two_tail_l:
    cmp   r13d, [rsp]
    jae   .Lmerge_two_tail_r
    lea   ecx, [r13 + r14]
    sub   ecx, [rsp]
    mov   eax, [rbx + r13*4]
    mov   [r12 + rcx*4], eax
    inc   r13d
    jmp   .Lmerge_two_tail_l
.Lmerge_two_tail_r:
    cmp   r14d, r15d
    jae   .Lmerge_two_out
    lea   ecx, [r13 + r14]
    sub   ecx, [rsp]
    mov   eax, [rbx + r14*4]
    mov   [r12 + rcx*4], eax
    inc   r14d
    jmp   .Lmerge_two_tail_r
.Lmerge_two_out:
    add   rsp, 8
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbp
    pop   rbx
    ret

# sort_idx(rdi = idx, esi = n, rdx = cmp, rcx = ctx, r8 = scratch) -> rax = comparisons
# BOTTOM-UP MERGE SORT. Pass 1 merges runs of 1 into runs of 2, pass 2 runs of 2 into runs of 4, and so on, going back and
# forth between idx and scratch; if the last pass leaves the answer in scratch it is copied back.
sort_idx:
    push  rbp
    mov   rbp, rsp
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    sub   rsp, 40                   # [rsp] cmp, [rsp+8] ctx, [rsp+16] comparisons: the "sortctx"; [rsp+24] lo
    mov   [rsp], rdx
    mov   [rsp + 8], rcx
    mov   qword ptr [rsp + 16], 0
    mov   rbx, rdi                  # rbx = where the runs are now (src)
    mov   r12, r8                   # r12 = where the next pass writes (dst)
    mov   r13d, esi                 # r13 = n
    mov   r14d, 1                   # r14 = width: the length of each run
    mov   r15, rdi                  # r15 = idx, the caller's array
.Lsort_idx_pass:
    cmp   r14d, r13d
    jae   .Lsort_idx_done
    mov   dword ptr [rsp + 24], 0
.Lsort_idx_pair:
    mov   eax, [rsp + 24]           # lo
    cmp   eax, r13d
    jae   .Lsort_idx_pass_end
    mov   edx, eax
    lea   ecx, [rax + r14]          # mid = min(lo + width, n)
    cmp   ecx, r13d
    cmova ecx, r13d
    lea   r8d, [rcx + r14]          # hi = min(mid + width, n)
    cmp   r8d, r13d
    cmova r8d, r13d
    mov   rdi, rbx
    mov   rsi, r12
    lea   r9, [rsp]
    call  merge_two
    mov   eax, [rsp + 24]
    lea   eax, [rax + r14*2]        # the next pair of runs
    mov   [rsp + 24], eax
    jmp   .Lsort_idx_pair
.Lsort_idx_pass_end:
    SORT_TRACE 4
    xchg  rbx, r12                  # dst becomes src
    add   r14d, r14d                # the runs are twice as long
    jmp   .Lsort_idx_pass
.Lsort_idx_done:
    cmp   rbx, r15
    je    .Lsort_idx_out
    mov   rdi, r15                  # the answer is in scratch: copy it to idx
    mov   rsi, rbx
    mov   ecx, r13d
    cld
    rep movsd
.Lsort_idx_out:
    mov   rax, [rsp + 16]
    add   rsp, 40
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    pop   rbp
    ret

# argsort(rdi = idx, esi = n, rdx = cmp, rcx = ctx, r8 = scratch) -> rax = comparisons
# idx[k] = k for every k, then sort_idx: afterwards idx lists the elements in sorted order, and the data has not moved.
argsort:
    xor   eax, eax
.Largsort_fill:
    cmp   eax, esi
    jae   .Largsort_go
    mov   [rdi + rax*4], eax
    inc   eax
    jmp   .Largsort_fill
.Largsort_go:
    jmp   sort_idx

# cmp_col_u8(rdi = column, esi = i, edx = j) -> eax = column[i] - column[j]   (a column of unsigned bytes)
cmp_col_u8:
    movzx eax, byte ptr [rdi + rsi]
    movzx ecx, byte ptr [rdi + rdx]
    sub   eax, ecx
    ret

# cmp_col_u16(rdi = column, esi = i, edx = j) -> eax = column[i] - column[j]   (a column of unsigned 16-bit numbers)
cmp_col_u16:
    movzx eax, word ptr [rdi + rsi*2]
    movzx ecx, word ptr [rdi + rdx*2]
    sub   eax, ecx
    ret

# cmp_col_u32(rdi = column, esi = i, edx = j) -> eax = -1, 0, or +1   (a difference could overflow 32 bits: compare instead)
cmp_col_u32:
    mov   r8d, [rdi + rsi*4]
    mov   ecx, [rdi + rdx*4]
    xor   eax, eax
    cmp   r8d, ecx
    seta  al                        # 1 if column[i] > column[j]
    sbb   eax, 0                    # minus 1 if column[i] < column[j]  (seta does not change the flags)
    ret

# cmp_name(rdi = name column, esi = i, edx = j) -> eax = negative, 0, or positive
# Entries are length-prefixed. Compare byte by byte with A-Z folded to a-z; if one name is a prefix of the other, the
# shorter sorts first.
cmp_name:
    imul  esi, esi, NAME_ENTRY
    imul  edx, edx, NAME_ENTRY
    add   rsi, rdi                  # rsi = entry i
    add   rdx, rdi                  # rdx = entry j
    movzx r8d, byte ptr [rsi]       # the two lengths
    movzx r9d, byte ptr [rdx]
    mov   r10d, r8d
    cmp   r10d, r9d
    cmova r10d, r9d                 # the shorter length
    xor   ecx, ecx
.Lcmp_name_next:
    cmp   ecx, r10d
    jae   .Lcmp_name_lengths
    movzx eax, byte ptr [rsi + rcx + 1]
    movzx r11d, byte ptr [rdx + rcx + 1]
    lea   edi, [rax - 'A']
    cmp   edi, 25
    ja    .Lcmp_name_a_done
    add   eax, 32
.Lcmp_name_a_done:
    lea   edi, [r11 - 'A']
    cmp   edi, 25
    ja    .Lcmp_name_b_done
    add   r11d, 32
.Lcmp_name_b_done:
    sub   eax, r11d
    jne   .Lcmp_name_out            # the first difference decides
    inc   ecx
    jmp   .Lcmp_name_next
.Lcmp_name_lengths:
    mov   eax, r8d
    sub   eax, r9d
.Lcmp_name_out:
    ret

# count_u8(rdi = bytes, esi = n, rdx = table) : table is 256 32-bit counters; table[v] = how many bytes equal v
count_u8:
    push  rdi
    push  rsi
    mov   rdi, rdx
    mov   ecx, 256
    xor   eax, eax
    cld
    rep stosd                       # zero the table
    pop   rsi
    pop   rdi
    xor   ecx, ecx
.Lcount_u8_next:
    cmp   ecx, esi
    jae   .Lcount_u8_done
    movzx eax, byte ptr [rdi + rcx]
    inc   dword ptr [rdx + rax*4]
    inc   ecx
    jmp   .Lcount_u8_next
.Lcount_u8_done:
    ret

# counting_sort_u8(rdi = bytes, esi = n): sort the bytes in place. Count each value, then write each value out count times.
counting_sort_u8:
    push  rbp
    mov   rbp, rsp
    sub   rsp, 1040                 # the table of 256 counters, and 16 bytes (which also keep rsp 16-byte aligned)
    mov   [rsp + 1024], rdi         # keep the array's address across the call
    mov   rdx, rsp                  # rdx = the table
    call  count_u8
    mov   r8, [rsp + 1024]          # r8 = where the next byte goes
    xor   ecx, ecx                  # v: the value being written out
.Lcounting_sort_u8_value:
    mov   edx, [rsp + rcx*4]        # how many bytes equal v
.Lcounting_sort_u8_write:
    test  edx, edx
    jz    .Lcounting_sort_u8_next_value
    mov   [r8], cl
    inc   r8
    dec   edx
    jmp   .Lcounting_sort_u8_write
.Lcounting_sort_u8_next_value:
    inc   ecx
    cmp   ecx, 256
    jb    .Lcounting_sort_u8_value
    leave
    ret

# counting_argsort_u8(rdi = idx, rsi = bytes, edx = n)
# idx[0..n-1] = the indexes of the bytes in ascending order, ties in their original order (STABLE), with no comparison at
# all: count each value; turn the counts into START POSITIONS (a running sum); then place each index at its value's next slot.
counting_argsort_u8:
    push  rbp
    mov   rbp, rsp
    sub   rsp, 1024                 # table[v]: how many bytes equal v, then where value v goes next
    mov   r8, rdi                   # r8 = idx
    mov   r9, rsi                   # r9 = bytes
    mov   r10d, edx                 # r10 = n
    mov   rdi, rsp
    mov   ecx, 256
    xor   eax, eax
    cld
    rep stosd                       # zero the table
    xor   ecx, ecx
.Lcounting_argsort_u8_count:
    cmp   ecx, r10d
    jae   .Lcounting_argsort_u8_sums
    movzx eax, byte ptr [r9 + rcx]
    inc   dword ptr [rsp + rax*4]
    inc   ecx
    jmp   .Lcounting_argsort_u8_count
.Lcounting_argsort_u8_sums:
    xor   ecx, ecx                  # v
    xor   edx, edx                  # running total
.Lcounting_argsort_u8_sum:
    mov   eax, [rsp + rcx*4]
    mov   [rsp + rcx*4], edx        # value v starts at the total of all smaller values
    add   edx, eax
    inc   ecx
    cmp   ecx, 256
    jb    .Lcounting_argsort_u8_sum
    xor   ecx, ecx                  # i
.Lcounting_argsort_u8_place:
    cmp   ecx, r10d
    jae   .Lcounting_argsort_u8_done
    movzx eax, byte ptr [r9 + rcx]  # the key of element i
    mov   edx, [rsp + rax*4]        # its next free slot
    mov   [r8 + rdx*4], ecx         # idx[slot] = i
    inc   dword ptr [rsp + rax*4]
    inc   ecx
    jmp   .Lcounting_argsort_u8_place
.Lcounting_argsort_u8_done:
    leave
    ret

# lower_bound_u32(rdi = sorted array, esi = n, edx = key) -> eax = the first index whose element is >= key (n if none),
#                                                            edx = probes (elements looked at)
lower_bound_u32:
    xor   eax, eax                  # lo
    mov   ecx, esi                  # hi
    xor   r8d, r8d                  # probes
.Llower_bound_u32_loop:
    cmp   eax, ecx
    jae   .Llower_bound_u32_done
    lea   r9d, [rax + rcx]
    shr   r9d, 1                    # mid
    inc   r8d
    cmp   [rdi + r9*4], edx
    jae   .Llower_bound_u32_left    # array[mid] >= key: the answer is mid or before
    lea   eax, [r9 + 1]             # array[mid] < key: the answer is after mid
    jmp   .Llower_bound_u32_loop
.Llower_bound_u32_left:
    mov   ecx, r9d
    jmp   .Llower_bound_u32_loop
.Llower_bound_u32_done:
    mov   edx, r8d
    ret

# upper_bound_u32(rdi = sorted array, esi = n, edx = key) -> eax = the first index whose element is > key; edx = probes
upper_bound_u32:
    xor   eax, eax
    mov   ecx, esi
    xor   r8d, r8d
.Lupper_bound_u32_loop:
    cmp   eax, ecx
    jae   .Lupper_bound_u32_done
    lea   r9d, [rax + rcx]
    shr   r9d, 1
    inc   r8d
    cmp   [rdi + r9*4], edx
    ja    .Lupper_bound_u32_left    # array[mid] > key: the answer is mid or before
    lea   eax, [r9 + 1]
    jmp   .Lupper_bound_u32_loop
.Lupper_bound_u32_left:
    mov   ecx, r9d
    jmp   .Lupper_bound_u32_loop
.Lupper_bound_u32_done:
    mov   edx, r8d
    ret
