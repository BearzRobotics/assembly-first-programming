# Challenge 2: recursive Fibonacci. fib(0)=0, fib(1)=1, fib(n)=fib(n-1)+fib(n-2).
.intel_syntax noprefix

.globl _start
.text
fib:
    push  rbp
    mov   rbp, rsp
    push  rbx
    push  r12
    mov   eax, edi
    cmp   edi, 1
    jbe   .Lfib_done            # fib(0)=0, fib(1)=1: the answer is n itself
    mov   ebx, edi              # ebx = n
    lea   edi, [rbx - 1]
    call  fib
    mov   r12d, eax             # r12 = fib(n-1)
    lea   edi, [rbx - 2]
    call  fib
    add   eax, r12d
.Lfib_done:
    pop   r12
    pop   rbx
    pop   rbp
    ret
_start:
    mov   edi, 10
    call  fib                   # 55
    mov   edi, eax
    mov   eax, 60
    syscall
