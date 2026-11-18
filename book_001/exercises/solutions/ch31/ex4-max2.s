.intel_syntax noprefix
.globl max2
max2:                       # int max2(int a, int b): a in edi, b in esi; result in eax (System V). No branch: cmov.
    mov    eax, edi
    cmp    edi, esi
    cmovl  eax, esi         # if a < b (signed), take b
    ret
