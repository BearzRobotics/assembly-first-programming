# Challenge 1: highest score. Invariant: at .next, eax = largest of the first ecx scores.
.intel_syntax noprefix

.globl _start
.data
scores: .byte 10, 12, 14, 9, 15, 11
.text
_start:
    xor   eax, eax                  # highest so far (all scores are >= 3)
    xor   ecx, ecx
.L_start_next:
    movzx edx, byte ptr [scores + rcx]
    cmp   edx, eax
    jbe   .L_start_skip             # not higher: keep eax
    mov   eax, edx                  # new highest
.L_start_skip:
    inc   ecx
    cmp   ecx, 6
    jb    .L_start_next
    mov   edi, eax
    mov   eax, 60
    syscall
