# greet.asm - a function for main.asm to call. It builds, but the program will not LINK. Find out why.
# Build with main.asm:   make          Run: ./greeter; echo $?      (prints the greeting twice, exits with 2)

# (the "global print_greeting" line was left out)
.intel_syntax noprefix

.globl greeting_count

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
