; bits.asm - look at numbers in registers and memory using GDB.
; Build: make    Debug: gdb ./bits

default rel                 ; boilerplate: use position-relative addressing (explained in Ch. 19)
global _start

section .data
word32: dd 0x12345678       ; a 4-byte value; how is it laid out in memory?

section .text
_start:
    mov rax, 200            ; 200 fits in 8 bits (max 255)
    mov rbx, 100
    add al, bl              ; 8-bit add: 200 + 100 = 300, which does not fit
    mov rcx, -1             ; all 64 bits set
    mov edx, [word32]       ; load 4 bytes from memory into edx
    mov rsi, 0xFF
    mov sil, 0x80           ; low byte only: 0x80 is -128 signed, 128 unsigned

    mov rax, 60             ; exit(0)
    mov rdi, 0
    syscall
