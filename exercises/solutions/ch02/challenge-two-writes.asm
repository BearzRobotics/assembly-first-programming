global _start
section .data
a: db "Hello", 10
alen: equ $ - a
b: db "World", 10
blen: equ $ - b
section .text
_start:
    mov rax, 1
    mov rdi, 1
    mov rsi, a
    mov rdx, alen
    syscall
    mov rax, 1
    mov rdi, 1
    mov rsi, b
    mov rdx, blen
    syscall
    mov rax, 60
    mov rdi, 0
    syscall
