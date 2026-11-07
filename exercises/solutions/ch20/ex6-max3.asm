# ex6: int max3(int a, int b, int c), called from C (ex6-max3.c).
.intel_syntax noprefix
.globl max3
.text
max3:
    mov   eax, edi
    cmp   eax, esi
    cmovl eax, esi                  # signed comparisons: C's int is signed
    cmp   eax, edx
    cmovl eax, edx
    ret
