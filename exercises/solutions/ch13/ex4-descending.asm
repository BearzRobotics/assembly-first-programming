; Exercise 4: sort DESCENDING by changing ONE instruction of insertion_sort: `jbe .place` becomes `jae .place`.
; (The loop now stops sliding the key left as soon as the element before it is >= the key.)
default rel
global _start
%include "io.inc"

section .data
numbers: dd 29, 3, 17, 8, 41, 5, 23, 11, 2, 19
N equ 10
defstr space, " "
defstr nl, 10

section .text
insertion_sort_desc:
    xor   eax, eax
    mov   ecx, 1
.outer:
    cmp   ecx, esi
    jae   .done
    mov   r8d, [rdi + rcx*4]
    mov   edx, ecx
.inner:
    test  edx, edx
    jz    .place
    inc   eax
    mov   r9d, [rdi + rdx*4 - 4]
    cmp   r9d, r8d
    jae   .place                    ; the ONE changed instruction (was jbe)
    mov   [rdi + rdx*4], r9d
    dec   edx
    jmp   .inner
.place:
    mov   [rdi + rdx*4], r8d
    inc   ecx
    jmp   .outer
.done:
    ret

_start:
    mov   rdi, numbers
    mov   esi, N
    call  insertion_sort_desc
    xor   ebx, ebx
.show:
    mov   edi, [numbers + rbx*4]
    call  write_num
    say   space
    inc   ebx
    cmp   ebx, N
    jb    .show
    say   nl
    mov   eax, 60
    xor   edi, edi
    syscall
