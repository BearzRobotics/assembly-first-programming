.intel_syntax noprefix
.globl add3
add3:                       # int add3(int a, int b, int c): a in edi, b in esi, c in edx; result in eax
    lea   eax, [rdi + rsi]
    add   eax, edx
    ret
