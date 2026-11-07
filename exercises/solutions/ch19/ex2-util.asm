# util.asm - a third file: one more exported function.
.intel_syntax noprefix

.globl shout
.data
text:   .ascii "HEY!\n"
.text
shout:
    mov eax, 1
    mov edi, 1
    mov rsi, offset text
    mov edx, 5
    syscall
    ret
