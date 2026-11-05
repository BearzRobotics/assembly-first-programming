; greet.asm - the second file of a two-file program: it OFFERS a function and a counter to other files.
; Build with main.asm:   make          Run: ./greeter; echo $?      (prints the greeting twice, exits with 2)
default rel

global print_greeting               ; export these two names so that other files can use them
; global greeting_count  (removed)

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
