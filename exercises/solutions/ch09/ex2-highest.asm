; Exercise 2: highest(rdi = array of bytes, rsi = count) -> eax = largest element
default rel
global _start
section .data
scores: db 10, 12, 14, 9, 15, 11
section .text
highest:
    xor   eax, eax
    xor   ecx, ecx
.next:
    movzx edx, byte [rdi + rcx]
    cmp   edx, eax
    jbe   .skip
    mov   eax, edx
.skip:
    inc   ecx
    cmp   rcx, rsi
    jb    .next
    ret
_start:
    mov   rdi, scores
    mov   esi, 6
    call  highest
    mov   edi, eax              ; 15
    mov   eax, 60
    syscall
