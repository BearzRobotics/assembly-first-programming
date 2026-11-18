# fixed.asm - no unmatched push, so ret finds the return address.
# Build: make    Run: ./broken
.intel_syntax noprefix

.globl _start

.data
hi:     .ascii "hi\n"
.equ hi_len, . - hi

.text

# greet: print "hi\n"
greet:
    mov   eax, 1
    mov   edi, 1
    mov   rsi, offset hi
    mov   edx, offset hi_len
    syscall
    ret

_start:
    mov   eax, 5
    call  greet
    mov   eax, 60
    xor   edi, edi
    syscall
