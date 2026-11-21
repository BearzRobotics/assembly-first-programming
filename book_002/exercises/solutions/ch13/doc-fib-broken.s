# doc-fib-broken.s - the same, but the first result is kept in rdx, a CALLER-saved register: the second call destroys it.
        .intel_syntax noprefix
        .globl  fib
        .text
fib:
        cmp     rdi, 2
        jl      .base
        push    r12
        mov     r12, rdi
        lea     rdi, [r12-1]
        call    fib
        mov     rdx, rax            # fib(n-1) in a register the callee may overwrite
        lea     rdi, [r12-2]
        call    fib                 # this call, which uses rdx for its own partial result, overwrites ours
        add     rax, rdx
        pop     r12
        ret
.base:
        mov     rax, rdi
        ret
        .section .note.GNU-stack,"",@progbits
