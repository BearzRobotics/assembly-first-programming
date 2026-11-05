; util.asm - a third file: one more exported function.
default rel
global shout
section .data
text: db "HEY!", 10
section .text
shout:
    mov eax, 1
    mov edi, 1
    mov rsi, text
    mov edx, 5
    syscall
    ret
