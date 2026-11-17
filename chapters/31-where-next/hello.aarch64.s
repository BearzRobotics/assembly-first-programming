// hello.aarch64.s - the Chapter 2 program for 64-bit ARM Linux. Answers to the six questions came from the Linux
// system call table for arm64 (write = 64, exit = 93, number in x8) and the AAPCS64 (arguments in x0..x7).
// It was ASSEMBLED, LINKED and DISASSEMBLED on an x86-64 machine; it was not RUN (there is no ARM machine or emulator here).
.globl _start
.text
_start:
    mov   x0, #1                // fd = 1 (standard output)
    adr   x1, msg               // buf: a PC-relative address, like [rip + msg]
    mov   x2, #19               // count
    mov   x8, #64               // system call number: write
    svc   #0                    // the "syscall" instruction of AArch64
    mov   x0, #7                // exit status
    mov   x8, #93               // system call number: exit
    svc   #0
.section .rodata
msg: .ascii "hello from AArch64\n"
