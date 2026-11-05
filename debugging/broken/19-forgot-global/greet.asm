; greet.asm - a function for main.asm to call. It builds, but the program will not LINK. Find out why.
; Build with main.asm:   make          Run: ./greeter; echo $?      (prints the greeting twice, exits with 2)
default rel

; (the "global print_greeting" line was left out)
global greeting_count

section .data
greeting:       db "Hello from another file!", 10   ; not exported: only this file can see it
greeting_len:   equ $ - greeting
greeting_count: dd 0                ; how many times print_greeting has run (exported)

section .text
print_greeting:
    mov   eax, 1                    ; write(1, greeting, greeting_len)
    mov   edi, 1
    mov   rsi, greeting
    mov   edx, greeting_len
    syscall
    inc   dword [greeting_count]    ; count it
    ret
