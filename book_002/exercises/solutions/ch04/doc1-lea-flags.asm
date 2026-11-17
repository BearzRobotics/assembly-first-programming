# Chapter 4, documentation exercise 1: LEA does not change the flags.
# stc sets the carry flag; lea computes 5 * rdi; setc reads the carry flag back. Exit status: 1 if the flag survived (it does).
.intel_syntax noprefix
.globl _start
.text
_start:
    mov   edi, 3
    stc                             # CF = 1
    lea   eax, [rdi+rdi*4]          # eax = 15; the flags are not touched
    setc  bl                        # bl = CF
    movzx edi, bl
    mov   eax, 60                   # exit(CF)
    syscall
