# greet.asm - the second file of a two-file program: it OFFERS a function and a counter to other files.
# Build with main.asm:   make          Run: ./greeter; echo $?      (prints the greeting twice, exits with 2)

.intel_syntax noprefix

.globl print_greeting               # export these two names so that other files can use them
# global greeting_count  (removed)

.data
greeting: .ascii "Hello from another file!\n"       # not exported: only this file can see it
.equ greeting_len, . - greeting
greeting_count: .long 0             # how many times print_greeting has run (exported)

.text
print_greeting:
    mov   eax, 1                    # write(1, greeting, greeting_len)
    mov   edi, 1
    mov   rsi, offset greeting
    mov   edx, offset greeting_len
    syscall
    inc   dword ptr [rip + greeting_count] # count it
    ret
