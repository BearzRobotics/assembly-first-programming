; Challenge 1: highest score. Invariant: at .next, eax = largest of the first ecx scores.
default rel
global _start
section .data
scores: db 10, 12, 14, 9, 15, 11
section .text
_start:
    xor   eax, eax                  ; highest so far (all scores are >= 3)
    xor   ecx, ecx
.next:
    movzx edx, byte [scores + rcx]
    cmp   edx, eax
    jbe   .skip                     ; not higher: keep eax
    mov   eax, edx                  ; new highest
.skip:
    inc   ecx
    cmp   ecx, 6
    jb    .next
    mov   edi, eax
    mov   eax, 60
    syscall
