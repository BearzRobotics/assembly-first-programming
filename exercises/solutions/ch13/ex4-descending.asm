# Exercise 4: sort DESCENDING by changing ONE instruction of insertion_sort: `jbe .place` becomes `jae .place`.
# (The loop now stops sliding the key left as soon as the element before it is >= the key.)
.intel_syntax noprefix

.globl _start
.include "io.inc"

.data
numbers: .long 29, 3, 17, 8, 41, 5, 23, 11, 2, 19
.equ N, 10
defstr space, " "
defstr nl, "\n"

.text
insertion_sort_desc:
    xor   eax, eax
    mov   ecx, 1
.Linsertion_sort_desc_outer:
    cmp   ecx, esi
    jae   .Linsertion_sort_desc_done
    mov   r8d, [rdi + rcx*4]
    mov   edx, ecx
.Linsertion_sort_desc_inner:
    test  edx, edx
    jz    .Linsertion_sort_desc_place
    inc   eax
    mov   r9d, [rdi + rdx*4 - 4]
    cmp   r9d, r8d
    jae   .Linsertion_sort_desc_place # the ONE changed instruction (was jbe)
    mov   [rdi + rdx*4], r9d
    dec   edx
    jmp   .Linsertion_sort_desc_inner
.Linsertion_sort_desc_place:
    mov   [rdi + rdx*4], r8d
    inc   ecx
    jmp   .Linsertion_sort_desc_outer
.Linsertion_sort_desc_done:
    ret

_start:
    mov   rdi, offset numbers
    mov   esi, offset N
    call  insertion_sort_desc
    xor   ebx, ebx
.L_start_show:
    mov   edi, [numbers + rbx*4]
    call  write_num
    say   space
    inc   ebx
    cmp   ebx, offset N
    jb    .L_start_show
    say   nl
    mov   eax, 60
    xor   edi, edi
    syscall
