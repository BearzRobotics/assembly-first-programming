.intel_syntax noprefix

.globl _start
.extern ping
.text
_start:
    mov edi, 4
    call ping            # 4 + 3 + 2 + 1 = 10
    mov edi, eax
    mov eax, 60
    syscall
