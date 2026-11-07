.intel_syntax noprefix

.globl _start
.data
scores: .byte 10, 12, 14, 9, 15, 11
.text
_start:
    movzx eax, byte ptr [rip + scores]
    mov   ebx, 2
    imul  eax, ebx
    mov   edi, eax
    mov   eax, 60
    syscall
