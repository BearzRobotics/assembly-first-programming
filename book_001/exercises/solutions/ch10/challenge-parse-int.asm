# Challenge: parse_int accepts an optional leading '+' or '-' and returns a signed 32-bit result.
# parse_int(rdi = text, rsi = length) -> rax = value (sign-extended), edx = status
#   0 ok, 1 empty, 2 not a number (a stray character, or a sign with no digits), 3 out of the range -2147483648..2147483647
.intel_syntax noprefix

.globl _start
.include "io.inc"

.data
defstr ask, "Integer: "
defstr ok_msg, "  ok: "
defstr minus, "-"
defstr nl, "\n"
defstr bad1, "  error: nothing was typed\n"
defstr bad2, "  error: not a number\n"
defstr bad3, "  error: outside the range -2147483648 to 2147483647\n"

.bss
line:   .skip 32

.text

parse_int:
    push  rbx                       # callee-saved: rbx = 1 if the number is negative
    xor   ebx, ebx
    test  rsi, rsi
    jz    .Lparse_int_empty
    movzx eax, byte ptr [rdi]
    cmp   al, '-'
    jne   .Lparse_int_plus
    mov   ebx, 1
    jmp   .Lparse_int_skip_sign
.Lparse_int_plus:
    cmp   al, '+'
    jne   .Lparse_int_digits
.Lparse_int_skip_sign:
    inc   rdi                       # step over the sign
    dec   rsi
    jz    .Lparse_int_not_number    # a sign and nothing else
.Lparse_int_digits:
    call  parse_uint                # rax = magnitude, edx = status (the push above aligned rsp)
    test  edx, edx
    jnz   .Lparse_int_out           # pass an error status straight through
    mov   r8d, 2147483647
    add   r8d, ebx                  # the limit is one larger for negative numbers: 2147483648
    cmp   rax, r8
    ja    .Lparse_int_range
    test  ebx, ebx
    jz    .Lparse_int_out
    neg   rax
    jmp   .Lparse_int_out
.Lparse_int_empty:
    xor   eax, eax
    mov   edx, 1
    jmp   .Lparse_int_out
.Lparse_int_not_number:
    xor   eax, eax
    mov   edx, 2
    jmp   .Lparse_int_out
.Lparse_int_range:
    xor   eax, eax
    mov   edx, 3
.Lparse_int_out:
    pop   rbx
    ret

# write_int(edi = signed number)
write_int:
    test  edi, edi
    jns   write_num                 # non-negative: tail call
    push  rbx
    mov   ebx, edi
    say   minus
    mov   edi, ebx
    neg   edi                       # -2147483648 becomes 0x80000000, which is right when read as unsigned
    pop   rbx
    jmp   write_num

_start:
.L_start_again:
    say   ask
    mov   rdi, offset line
    mov   esi, 32
    call  read_line
    cmp   rax, -1
    je    .L_start_quit
    mov   rdi, offset line
    mov   rsi, rax
    call  parse_int
    test  edx, edx
    jz    .L_start_valid
    cmp   edx, 1
    je    .L_start_e1
    cmp   edx, 2
    je    .L_start_e2
    say   bad3
    jmp   .L_start_again
.L_start_e1:
    say   bad1
    jmp   .L_start_again
.L_start_e2:
    say   bad2
    jmp   .L_start_again
.L_start_valid:
    mov   r12d, eax
    say   ok_msg
    mov   edi, r12d
    call  write_int
    say   nl
    jmp   .L_start_again
.L_start_quit:
    say   nl
    mov   eax, 60
    xor   edi, edi
    syscall
