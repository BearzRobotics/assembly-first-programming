# doc-fib-ok.s - fib(n) = n < 2 ? n : fib(n-1) + fib(n-2); the first result lives in rbx, a CALLEE-saved register (saved and restored).
        .intel_syntax noprefix
        .globl  fib
        .text
fib:
        cmp     rdi, 2
        jl      .base
        push    rbx
        push    r12
        sub     rsp, 8
        mov     r12, rdi            # n (callee-saved: survives both calls)
        lea     rdi, [r12-1]
        call    fib
        mov     rbx, rax            # fib(n-1)
        lea     rdi, [r12-2]
        call    fib
        add     rax, rbx
        add     rsp, 8
        pop     r12
        pop     rbx
        ret
.base:
        mov     rax, rdi
        ret
        .section .note.GNU-stack,"",@progbits
