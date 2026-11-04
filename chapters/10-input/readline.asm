; readline.asm - ask for a name, read one line, greet. Shows read_line's two results.
; Build: make    Run: ./readline        Try: printf 'Mira\n' | ./readline
default rel
global _start
%include "io.inc"

section .data
defstr ask,     "Name: "
defstr hello,   "Hello, "
defstr bang,    "!", 10
defstr cut,     "(your name was longer than 16 characters, so it was cut)", 10
defstr bye,     "No name entered (end of input).", 10

section .bss
name: resb 16                       ; room for 16 characters

section .text
_start:
    say   ask
    mov   rdi, name
    mov   esi, 16
    call  read_line                 ; rax = length (or -1), edx = 1 if truncated
    cmp   rax, -1
    je    .eof
    mov   r12, rax                  ; r12, r13 are callee-saved: they survive the calls below
    mov   r13d, edx

    say   hello
    mov   rdi, name
    mov   rsi, r12
    call  write_buf
    say   bang
    test  r13d, r13d
    jz    .done
    say   cut
.done:
    mov   eax, 60
    xor   edi, edi
    syscall
.eof:
    say   bye
    mov   eax, 60
    mov   edi, 1
    syscall
