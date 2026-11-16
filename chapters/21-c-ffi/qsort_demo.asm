# qsort_demo.asm: hand libc a pointer to OUR function. qsort calls it back: assembly called by C called by assembly.
.intel_syntax noprefix

.section .data
scores: .long 14, 9, 17, 3, 12, 18, 8
.equ COUNT, (. - scores) / 4

.section .rodata
fmt:   .asciz "%d "
nl:    .asciz "\n"

.text
# int compare_desc(const void *a, const void *b): qsort passes ADDRESSES of two elements. Return <0, 0, >0.
# Sorting highest first: a comes first when *a > *b.
compare_desc:
    mov   eax, [rsi]                # *b
    cmp   eax, [rdi]                # *b - *a, compared
    mov   eax, 0
    seta  al                        # *b > *a  ->  1   (a belongs after b)
    mov   ecx, 0
    setb  cl                        # *b < *a  ->  1
    sub   eax, ecx                  # +1, 0, or -1: never a subtraction of the values (which can overflow)
    ret

.globl main
main:
    push  rbp
    mov   rbp, rsp
    push  rbx
    sub   rsp, 8
    lea   rdi, [rip + scores]       # qsort(void *base, size_t nmemb, size_t size, int (*compar)(const void *, const void *))
    mov   esi, offset COUNT
    mov   edx, 4
    lea   rcx, [rip + compare_desc] # a function's address is just a label's address
    call  qsort@PLT

    xor   ebx, ebx
.Lmain_print:
    lea   rdi, [rip + fmt]
    lea   rax, [rip + scores]
    mov   esi, [rax + rbx*4]
    xor   eax, eax
    call  printf@PLT
    inc   ebx
    cmp   ebx, offset COUNT
    jb    .Lmain_print
    lea   rdi, [rip + nl]
    xor   eax, eax
    call  printf@PLT

    # And the same idea in miniature: call through a register.
    lea   rax, [rip + compare_desc]
    lea   rdi, [rip + scores]       # *a = 18
    lea   rsi, [rip + scores + 4]   # *b = 17
    call  rax                       # an indirect call: the address comes from the register
    mov   esi, eax
    lea   rdi, [rip + fmt]
    xor   eax, eax
    call  printf@PLT                # prints compare_desc(18, 17) = -1
    lea   rdi, [rip + nl]
    xor   eax, eax
    call  printf@PLT

    xor   eax, eax
    add   rsp, 8
    pop   rbx
    pop   rbp
    ret
