; fixed.asm - the entry point is spelled _start, so ld starts the program at the right place.
; Build: make    Run: ./fixed; echo $?    (prints Hello!, exits with 5)
default rel
global _start                       ; the entry point must be called _start (or named with ld -e)

section .data
message: db "Hello!", 10
length:  equ $ - message

section .text
helper:                             ; a small function, written before the main code
    mov   eax, 1
    mov   edi, 1
    mov   rsi, message
    mov   edx, length
    syscall
    ret

_start:
    call  helper
    mov   eax, 60
    mov   edi, 5
    syscall
