# number.asm - read lines, parse each as an unsigned number, report the result.
# Build: make    Run: ./number          Try: printf '42\n\nabc\n4294967296\n' | ./number
.intel_syntax noprefix

.globl _start
.include "io.inc"

.data
defstr ask, "Number: "
defstr ok_msg, "  ok: "
defstr nl, "\n"
defstr empty_msg, "  error: nothing was typed\n"
defstr digit_msg, "  error: only the digits 0-9 are allowed\n"
defstr big_msg, "  error: larger than 4294967295\n"
defstr long_msg, "  error: line too long\n"

.bss
line:   .skip 32

.text
_start:
.L_start_again:
    say   ask
    mov   rdi, offset line
    mov   esi, 32
    call  read_line
    cmp   rax, -1
    je    .L_start_quit             # end of input
    test  edx, edx
    jnz   .L_start_too_long

    mov   rdi, offset line
    mov   rsi, rax                  # length from read_line
    call  parse_uint                # rax = value, edx = status
after_parse:                        # a label to put a debugger breakpoint on (see the chapter)
    test  edx, edx
    jz    .L_start_valid
    cmp   edx, 1
    je    .L_start_empty
    cmp   edx, 2
    je    .L_start_digit
    say   big_msg
    jmp   .L_start_again
.L_start_empty:
    say   empty_msg
    jmp   .L_start_again
.L_start_digit:
    say   digit_msg
    jmp   .L_start_again
.L_start_too_long:
    say   long_msg
    jmp   .L_start_again
.L_start_valid:
    mov   r12d, eax                 # keep the value across the next call
    say   ok_msg
    mov   edi, r12d
    call  write_num
    say   nl
    jmp   .L_start_again

.L_start_quit:
    say   nl
    mov   eax, 60
    xor   edi, edi
    syscall
