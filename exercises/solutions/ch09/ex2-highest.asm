# Exercise 2: highest(rdi = array of bytes, rsi = count) -> eax = largest element
.intel_syntax noprefix

.globl _start
.data
scores: .byte 10, 12, 14, 9, 15, 11
.text
highest:
    xor   eax, eax
    xor   ecx, ecx
.Lhighest_next:
    movzx edx, byte ptr [rdi + rcx]
    cmp   edx, eax
    jbe   .Lhighest_skip
    mov   eax, edx
.Lhighest_skip:
    inc   ecx
    cmp   rcx, rsi
    jb    .Lhighest_next
    ret
_start:
    mov   rdi, offset scores
    mov   esi, 6
    call  highest
    mov   edi, eax              # 15
    mov   eax, 60
    syscall
