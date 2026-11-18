# fixed.asm - the entry point is spelled _start, so ld starts the program at the right place.
# Build: make    Run: ./fixed; echo $?    (prints Hello!, exits with 5)
.intel_syntax noprefix

.globl _start                       # the entry point must be called _start (or named with ld -e)

.data
message: .ascii "Hello!\n"
.equ length, . - message

.text
helper:                             # a small function, written before the main code
    mov   eax, 1
    mov   edi, 1
    mov   rsi, offset message
    mov   edx, offset length
    syscall
    ret

_start:
    call  helper
    mov   eax, 60
    mov   edi, 5
    syscall
