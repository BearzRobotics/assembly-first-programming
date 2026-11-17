# broken.asm - should print "Hello!" and exit with status 5. The build SUCCEEDS, but running it crashes. Find out why.
# Build: make    Run: ./broken; echo $?
.intel_syntax noprefix

.globl start                        # <- the entry point should be called _start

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

start:
    call  helper
    mov   eax, 60
    mov   edi, 5
    syscall
