; broken.asm - should print "hi" and exit 0. It crashes. Find out why.
; Build: make    Run: ./broken
default rel
global _start

section .data
hi: db "hi", 10
hi_len: equ $ - hi

section .text

; greet: print "hi\n"
greet:
    push  rax                       ; save rax, just in case
    mov   eax, 1
    mov   edi, 1
    mov   rsi, hi
    mov   edx, hi_len
    syscall
    ret

_start:
    mov   eax, 5
    call  greet
    mov   eax, 60
    xor   edi, edi
    syscall
