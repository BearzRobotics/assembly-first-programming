; broken.asm - should print "Hello!" and exit with status 5. The build SUCCEEDS, but running it crashes. Find out why.
; Build: make    Run: ./broken; echo $?
default rel
global start                        ; <- the entry point should be called _start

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

start:
    call  helper
    mov   eax, 60
    mov   edi, 5
    syscall
