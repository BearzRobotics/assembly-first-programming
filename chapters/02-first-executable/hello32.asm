# hello32.asm - OPTIONAL: the same program as hello.asm, for 32-bit Linux (the way many older tutorials do it).
# Differences from the 64-bit version: "bits 32", `int 0x80` instead of `syscall`, different system call numbers
# (write = 4, exit = 1), and arguments in ebx, ecx, edx instead of rdi, rsi, rdx.
# Build: make hello32        Run: ./hello32
# (Needs a Linux kernel with 32-bit support, which most have: see Appendix C section C.8.)
.intel_syntax noprefix

.globl _start

.data
message: .ascii "Hello, world!\n"
.equ length, . - message

.text
_start:
    mov eax, 4              # system call number 4 = write      (64-bit Linux: 1)
    mov ebx, 1              # file descriptor 1 = standard output
    mov ecx, offset message # address of the bytes
    mov edx, offset length  # how many bytes
    int 0x80                # software interrupt 0x80: "kernel, please"

    mov eax, 1              # system call number 1 = exit       (64-bit Linux: 60)
    mov ebx, 0              # exit status
    int 0x80
