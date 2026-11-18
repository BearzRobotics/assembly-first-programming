# broken.asm - should print "hi" and exit 0. It crashes. Find out why.
# Build: make    Run: ./broken
.intel_syntax noprefix

.globl _start

.data
hi:     .ascii "hi\n"
.equ hi_len, . - hi

.text

# greet: print "hi\n"
greet:
    push  rax                       # save rax, just in case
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
