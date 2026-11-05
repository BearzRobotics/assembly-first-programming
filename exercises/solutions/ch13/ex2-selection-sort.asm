; Exercise 2: SELECTION sort. Find the smallest of the unsorted part, swap it to the front of that part.
; It makes the same number of comparisons whatever the order: n(n-1)/2.
default rel
global _start
%include "io.inc"

section .data
numbers: dd 29, 3, 17, 8, 41, 5, 23, 11, 2, 19
N equ 10
defstr cmp_text, " comparisons", 10
defstr space, " "
defstr nl, 10

section .text
; selection_sort(rdi = array, esi = count) -> eax = comparisons
selection_sort:
    xor   eax, eax
    cmp   esi, 2
    jb    .done                     ; 0 or 1 elements: nothing to do
    mov   r8d, esi
    dec   r8d                       ; the outer loop runs for i = 0 .. n-2
    xor   ecx, ecx                  ; i
.outer:
    mov   edx, ecx                  ; index of the smallest so far
    lea   r9d, [rcx + 1]            ; j
.inner:
    cmp   r9d, esi
    jae   .swap
    inc   eax                       ; one comparison
    mov   r10d, [rdi + r9*4]
    cmp   r10d, [rdi + rdx*4]
    jae   .skip                     ; array[j] >= array[smallest]
    mov   edx, r9d
.skip:
    inc   r9d
    jmp   .inner
.swap:
    mov   r10d, [rdi + rcx*4]
    mov   r11d, [rdi + rdx*4]
    mov   [rdi + rcx*4], r11d
    mov   [rdi + rdx*4], r10d
    inc   ecx
    cmp   ecx, r8d
    jb    .outer
.done:
    ret

_start:
    mov   rdi, numbers
    mov   esi, N
    call  selection_sort
    mov   r12d, eax
    xor   ebx, ebx
.show:
    mov   edi, [numbers + rbx*4]
    call  write_num
    say   space
    inc   ebx
    cmp   ebx, N
    jb    .show
    say   nl
    mov   edi, r12d
    call  write_num
    say   cmp_text
    mov   eax, 60
    xor   edi, edi
    syscall
