# asm_double.asm - a function written in assembly that OTHER languages call.  int32 asm_double(int32 x) = 2 * x
.intel_syntax noprefix

.globl asm_double
.text
asm_double:
    lea   eax, [rdi + rdi]          # first argument is in edi (System V); the result goes in eax
    ret
