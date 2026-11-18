.intel_syntax noprefix

.globl _start
.data
a:      .ascii "Hello\n"
.equ alen, . - a
b:      .ascii "World\n"
.equ blen, . - b
.text
_start:
    mov rax, 1
    mov rdi, 1
    mov rsi, offset a
    mov rdx, offset alen
    syscall
    mov rax, 1
    mov rdi, 1
    mov rsi, offset b
    mov rdx, offset blen
    syscall
    mov rax, 60
    mov rdi, 0
    syscall
