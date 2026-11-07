# printf_noal.asm: printf_demo's second call with one line changed: al = 0 instead of 1. Nothing crashes. See the chapter.
.intel_syntax noprefix

.section .rodata
fmt: .asciz "average ability score: %.2f\n"
avg: .double 12.5

.text
.globl main
main:
    sub   rsp, 8                    # keep the stack aligned (entry is 8 off)
    lea   rdi, [rip + fmt]
    movsd xmm0, [rip + avg]         # the argument IS in xmm0...
    xor   eax, eax                  # ...but al = 0 tells printf "no vector registers are used": it never looks at xmm0
    call  printf@PLT
    xor   eax, eax
    add   rsp, 8
    ret
