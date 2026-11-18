# Exercise 2: count down instead of up. dec sets ZF, so no cmp is needed.
.intel_syntax noprefix

.globl _start
.data
scores: .byte 10, 12, 14, 9, 15, 11
.text
_start:
    xor   eax, eax
    mov   ecx, 6                        # ecx = number of scores left
.L_start_next:
    movzx edx, byte ptr [scores + rcx - 1] # last score first
    add   eax, edx
    dec   ecx
    jnz   .L_start_next                 # repeat until ecx reaches 0
    mov   edi, eax
    mov   eax, 60
    syscall
