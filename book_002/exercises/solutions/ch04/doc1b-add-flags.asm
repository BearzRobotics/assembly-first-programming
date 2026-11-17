# The contrast for doc1-lea-flags.asm: ADD changes the flags. stc, then add 1 + 1 (no carry out): the carry flag is now 0.
.intel_syntax noprefix
.globl _start
.text
_start:
    mov   edi, 3
    stc
    mov   eax, 1
    add   eax, 1                    # CF = 0 now
    setc  bl
    movzx edi, bl
    mov   eax, 60
    syscall
