; fixed.asm - a 64-bit program must use `syscall` with the 64-bit call numbers.
; Build: make    Run: ./fixed; echo $?    (prints the greeting, exits with status 3)
default rel
global _start

section .data
message: db "Hello, world!", 10
length:  equ $ - message

section .text
_start:
    mov rax, 1              ; write (64-bit number)
    mov rdi, 1              ; standard output
    mov rsi, message
    mov rdx, length
    syscall                 ; the 64-bit way: matches the 64-bit numbers above

    mov rax, 60             ; exit (64-bit number)
    mov rdi, 3
    syscall
