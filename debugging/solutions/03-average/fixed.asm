# fixed.asm - average of 200 and 100, using registers wide enough for the sum.
.intel_syntax noprefix

.globl _start

.text
_start:
    mov eax, 200
    mov ebx, 100
    add eax, ebx            # 300 fits comfortably in 32 bits
    shr eax, 1              # divide by 2
    mov edi, eax            # exit status = 150
    mov eax, 60
    syscall
