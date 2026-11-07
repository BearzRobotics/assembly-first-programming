# broken.asm - a 64-bit program that should print "Hello, world!". It prints nothing at all. Find out why.
# Build: make    Run: ./broken; echo $?
.intel_syntax noprefix

.globl _start

.data
message: .ascii "Hello, world!\n"
.equ length, . - message

.text
_start:
    mov rax, 1              # write (64-bit number)
    mov rdi, 1              # standard output
    mov rsi, offset message
    mov rdx, offset length
    int 0x80                # <- the 32-bit way to call the kernel

    mov rax, 60             # exit (64-bit number)
    mov rdi, 3
    syscall
