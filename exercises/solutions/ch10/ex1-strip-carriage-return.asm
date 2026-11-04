; number.asm - read lines, parse each as an unsigned number, report the result.
; Build: make    Run: ./number          Try: printf '42\n\nabc\n4294967296\n' | ./number
default rel
global _start
%include "io.inc"

section .data
defstr ask,       "Number: "
defstr ok_msg,    "  ok: "
defstr nl,        10
defstr empty_msg, "  error: nothing was typed", 10
defstr digit_msg, "  error: only the digits 0-9 are allowed", 10
defstr big_msg,   "  error: larger than 4294967295", 10
defstr long_msg,  "  error: line too long", 10

section .bss
line: resb 32

section .text
_start:
.again:
    say   ask
    mov   rdi, line
    mov   esi, 32
    call  read_line
    cmp   rax, -1
    je    .quit                     ; end of input
    test  edx, edx
    jnz   .too_long

    mov   rsi, rax                  ; length from read_line
    test  rsi, rsi
    jz    .no_cr
    cmp   byte [line + rsi - 1], 13 ; a carriage return before the newline? (Windows line ending)
    jne   .no_cr
    dec   rsi                       ; drop it
.no_cr:
    mov   rdi, line
    call  parse_uint                ; rax = value, edx = status
    test  edx, edx
    jz    .valid
    cmp   edx, 1
    je    .empty
    cmp   edx, 2
    je    .digit
    say   big_msg
    jmp   .again
.empty:
    say   empty_msg
    jmp   .again
.digit:
    say   digit_msg
    jmp   .again
.too_long:
    say   long_msg
    jmp   .again
.valid:
    mov   r12d, eax                 ; keep the value across the next call
    say   ok_msg
    mov   edi, r12d
    call  write_num
    say   nl
    jmp   .again

.quit:
    say   nl
    mov   eax, 60
    xor   edi, edi
    syscall
