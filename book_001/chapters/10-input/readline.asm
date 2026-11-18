# readline.asm - ask for a name, read one line, greet. Shows read_line's two results.
# Build: make    Run: ./readline        Try: printf 'Mira\n' | ./readline
.intel_syntax noprefix

.globl _start
.include "io.inc"

.data
defstr ask, "Name: "
defstr hello, "Hello, "
defstr bang, "!\n"
defstr cut, "(your name was longer than 16 characters, so it was cut)\n"
defstr bye, "No name entered (end of input).\n"

.bss
name:   .skip 16                    # room for 16 characters

.text
_start:
    say   ask
    mov   rdi, offset name
    mov   esi, 16
    call  read_line                 # rax = length (or -1), edx = 1 if truncated
    cmp   rax, -1
    je    .L_start_eof
    mov   r12, rax                  # r12, r13 are callee-saved: they survive the calls below
    mov   r13d, edx

    say   hello
    mov   rdi, offset name
    mov   rsi, r12
    call  write_buf
    say   bang
    test  r13d, r13d
    jz    .L_start_done
    say   cut
.L_start_done:
    mov   eax, 60
    xor   edi, edi
    syscall
.L_start_eof:
    say   bye
    mov   eax, 60
    mov   edi, 1
    syscall
