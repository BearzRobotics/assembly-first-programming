.intel_syntax noprefix

.globl _start
.text
_start:
    mov rax, -1
    mov eax, 5
    mov rbx, -1
    mov bx, 5
    mov eax, 60
    xor edi, edi
    syscall
