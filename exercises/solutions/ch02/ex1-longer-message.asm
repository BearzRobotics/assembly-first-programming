; hello.asm - print a message, then exit.
; Build: make     Run: ./hello

global _start               ; make the label _start visible to the linker

section .data
message: db "Hello, Dakota the Brave!", 10    ; 10 is the newline character
length:  equ $ - message            ; assembler computes the byte count

section .text
_start:
    mov rax, 1              ; system call number 1 = write
    mov rdi, 1              ; file descriptor 1 = standard output
    mov rsi, message        ; address of the bytes to write
    mov rdx, length         ; how many bytes
    syscall                 ; ask the kernel to do it

    mov rax, 60             ; system call number 60 = exit
    mov rdi, 0              ; exit status 0 = success
    syscall
