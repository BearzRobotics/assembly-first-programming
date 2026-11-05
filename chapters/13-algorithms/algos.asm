; algos.asm - searching and sorting, with the COST counted.
; Linear search and binary search on a million sorted numbers; insertion sort on a thousand.
; Every routine returns how many comparisons it made, so we can see what each idea costs.
; Build: make    Run: ./algos
default rel
global _start
%include "io.inc"

N_BIG   equ 1000000                 ; numbers in the big sorted array: 0, 2, 4, ... (the even numbers)
N_SMALL equ 1000                    ; numbers to sort

section .data
defstr h_search,   "Searching 1000000 sorted numbers (0, 2, 4, ... 1999998):", 10
defstr h_sort,     10, "Insertion sort of 1000 numbers:", 10
defstr target_is,  "target "
defstr colon_nl,   ":", 10
defstr lbl_linear, "  linear search: "
defstr lbl_binary, "  binary search: "
defstr found_at,   "found at index "
defstr not_found,  "not found"
defstr comma,      ", "
defstr cmp_text,   " comparisons", 10
defstr lbl_sorted, "  already sorted: "
defstr lbl_rev,    "  reversed:       "
defstr lbl_rand,   "  pseudo-random:  "
defstr yes_text,   "  (result is sorted: yes)", 10
defstr no_text,    "  (result is sorted: NO)", 10

section .bss
big:   resd N_BIG
small: resd N_SMALL

section .text

; linear_search(rdi = array, esi = count, edx = target) -> rax = index, or -1;  rdx = comparisons made
; Look at every element in order until the target is found or the elements run out.
linear_search:
    mov   r8d, edx                  ; the target (edx is needed for the result)
    xor   ecx, ecx                  ; i = 0
.next:
    cmp   ecx, esi
    jae   .missing                  ; ran out of elements
    cmp   [rdi + rcx*4], r8d        ; one comparison: array[i] against the target
    je    .found
    inc   ecx
    jmp   .next
.found:
    mov   eax, ecx
    lea   edx, [rcx + 1]            ; elements 0..i were compared: i + 1 comparisons
    ret
.missing:
    mov   rax, -1
    mov   edx, esi                  ; every element was compared
    ret

; binary_search(rdi = array, esi = count, edx = target) -> rax = index, or -1;  rdx = comparisons made
; The array must be SORTED (ascending, unsigned). Invariant: if the target is present, its index is in [lo, hi).
; Each step looks at the middle of that range and throws half of it away.
binary_search:
    mov   r8d, edx                  ; the target
    xor   ecx, ecx                  ; lo = 0
    mov   r9d, esi                  ; hi = count (one past the last candidate)
    xor   r10d, r10d                ; comparisons so far
.again:
    cmp   ecx, r9d
    jae   .missing                  ; the range [lo, hi) is empty: the target is not here
    mov   eax, r9d
    sub   eax, ecx
    shr   eax, 1
    add   eax, ecx                  ; mid = lo + (hi - lo) / 2   (hi + lo could overflow 32 bits)
    inc   r10d
    mov   r11d, [rdi + rax*4]
    cmp   r11d, r8d                 ; one comparison: array[mid] against the target
    je    .found
    jb    .go_right                 ; array[mid] < target: the target can only be to the right
    mov   r9d, eax                  ; array[mid] > target: hi = mid
    jmp   .again
.go_right:
    lea   ecx, [rax + 1]            ; lo = mid + 1
    jmp   .again
.found:
    mov   edx, r10d
    ret
.missing:
    mov   rax, -1
    mov   edx, r10d
    ret

; insertion_sort(rdi = array, esi = count) -> rax = comparisons made
; Invariant: before step i, array[0 .. i-1] is already sorted. Step i takes array[i] (the key) and slides it
; left past every larger element until it fits, then drops it in.
insertion_sort:
    xor   eax, eax                  ; comparisons
    mov   ecx, 1                    ; i = 1 (one element is trivially sorted)
.outer:
    cmp   ecx, esi
    jae   .done
    mov   r8d, [rdi + rcx*4]        ; the key
    mov   edx, ecx                  ; j = i: where the key would go
.inner:
    test  edx, edx
    jz    .place                    ; reached the front
    inc   eax                       ; one comparison coming
    mov   r9d, [rdi + rdx*4 - 4]    ; array[j-1]
    cmp   r9d, r8d
    jbe   .place                    ; array[j-1] <= key: the key belongs at j
    mov   [rdi + rdx*4], r9d        ; shift the larger element one place right
    dec   edx
    jmp   .inner
.place:
    mov   [rdi + rdx*4], r8d
    inc   ecx
    jmp   .outer
.done:
    ret

; is_sorted(rdi = array, esi = count) -> eax = 1 if ascending (unsigned), else 0.  A check, not an algorithm.
is_sorted:
    mov   eax, 1
    mov   ecx, 1
.next:
    cmp   ecx, esi
    jae   .done
    mov   edx, [rdi + rcx*4 - 4]
    cmp   edx, [rdi + rcx*4]
    ja    .bad
    inc   ecx
    jmp   .next
.bad:
    xor   eax, eax
.done:
    ret

; fill_small(edi = mode): fill `small` with 0 = ascending, 1 = descending, 2 = pseudo-random numbers.
; The pseudo-random numbers come from a tiny generator with a fixed start, so every run is identical:
;   x = x * 1664525 + 1013904223 (mod 2^32), and the number stored is x >> 16.
fill_small:
    xor   ecx, ecx
    mov   r8d, 12345                ; generator state
.next:
    cmp   edi, 1
    je    .reverse
    ja    .random
    mov   eax, ecx
    jmp   .store
.reverse:
    mov   eax, N_SMALL - 1
    sub   eax, ecx
    jmp   .store
.random:
    imul  r8d, r8d, 1664525
    add   r8d, 1013904223
    mov   eax, r8d
    shr   eax, 16
.store:
    mov   [small + rcx*4], eax
    inc   ecx
    cmp   ecx, N_SMALL
    jb    .next
    ret

; report_search(rdi = label, esi = label length, rax = index or -1, edx = comparisons): print one result line
report_search:
    push  r12
    push  r13
    mov   r12, rax
    mov   r13d, edx
    call  write_buf                 ; the label
    cmp   r12, -1
    je    .no
    say   found_at
    mov   edi, r12d
    call  write_num
    jmp   .count
.no:
    say   not_found
.count:
    say   comma
    mov   edi, r13d
    call  write_num
    say   cmp_text
    pop   r13
    pop   r12
    ret

; run_search(edi = target): search for it both ways in `big`, and print both results
run_search:
    push  r12
    mov   r12d, edi
    say   target_is
    mov   edi, r12d
    call  write_num
    say   colon_nl
    mov   rdi, big
    mov   esi, N_BIG
    mov   edx, r12d
    call  linear_search
    mov   rdi, lbl_linear
    mov   esi, lbl_linear_len
    call  report_search
    mov   rdi, big
    mov   esi, N_BIG
    mov   edx, r12d
    call  binary_search
    mov   rdi, lbl_binary
    mov   esi, lbl_binary_len
    call  report_search
    pop   r12
    ret

; run_sort(rdi = label, esi = label length, edx = mode): fill, sort, count, check
run_sort:
    push  r12
    push  r13
    push  r14
    mov   r12, rdi
    mov   r13d, esi
    mov   edi, edx
    call  fill_small
    mov   rdi, small
    mov   esi, N_SMALL
    call  insertion_sort
    mov   r14d, eax
    mov   rdi, r12
    mov   esi, r13d
    call  write_buf
    mov   edi, r14d
    call  write_num
    say   cmp_text
    mov   rdi, small
    mov   esi, N_SMALL
    call  is_sorted
    test  eax, eax
    jz    .bad
    say   yes_text
    jmp   .out
.bad:
    say   no_text
.out:
    pop   r14
    pop   r13
    pop   r12
    ret

_start:
    xor   ecx, ecx                  ; big[i] = 2 * i
.fill:
    lea   eax, [rcx*2]
    mov   [big + rcx*4], eax
    inc   ecx
    cmp   ecx, N_BIG
    jb    .fill
    say   h_search
    mov   edi, 1999998              ; the last element
    call  run_search
    mov   edi, 1000000              ; the middle
    call  run_search
    mov   edi, 7                    ; not present (odd)
    call  run_search
    say   h_sort
    mov   rdi, lbl_sorted
    mov   esi, lbl_sorted_len
    xor   edx, edx
    call  run_sort
    mov   rdi, lbl_rev
    mov   esi, lbl_rev_len
    mov   edx, 1
    call  run_sort
    mov   rdi, lbl_rand
    mov   esi, lbl_rand_len
    mov   edx, 2
    call  run_sort
    mov   eax, 60
    xor   edi, edi
    syscall
