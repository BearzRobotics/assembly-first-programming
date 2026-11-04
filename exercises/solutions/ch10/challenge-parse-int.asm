; Challenge: parse_int accepts an optional leading '+' or '-' and returns a signed 32-bit result.
; parse_int(rdi = text, rsi = length) -> rax = value (sign-extended), edx = status
;   0 ok, 1 empty, 2 not a number (a stray character, or a sign with no digits), 3 out of the range -2147483648..2147483647
default rel
global _start
%include "io.inc"

section .data
defstr ask,     "Integer: "
defstr ok_msg,  "  ok: "
defstr minus,   "-"
defstr nl,      10
defstr bad1,    "  error: nothing was typed", 10
defstr bad2,    "  error: not a number", 10
defstr bad3,    "  error: outside the range -2147483648 to 2147483647", 10

section .bss
line: resb 32

section .text

parse_int:
    push  rbx                       ; callee-saved: rbx = 1 if the number is negative
    xor   ebx, ebx
    test  rsi, rsi
    jz    .empty
    movzx eax, byte [rdi]
    cmp   al, '-'
    jne   .plus
    mov   ebx, 1
    jmp   .skip_sign
.plus:
    cmp   al, '+'
    jne   .digits
.skip_sign:
    inc   rdi                       ; step over the sign
    dec   rsi
    jz    .not_number               ; a sign and nothing else
.digits:
    call  parse_uint                ; rax = magnitude, edx = status (the push above aligned rsp)
    test  edx, edx
    jnz   .out                      ; pass an error status straight through
    mov   r8d, 2147483647
    add   r8d, ebx                  ; the limit is one larger for negative numbers: 2147483648
    cmp   rax, r8
    ja    .range
    test  ebx, ebx
    jz    .out
    neg   rax
    jmp   .out
.empty:
    xor   eax, eax
    mov   edx, 1
    jmp   .out
.not_number:
    xor   eax, eax
    mov   edx, 2
    jmp   .out
.range:
    xor   eax, eax
    mov   edx, 3
.out:
    pop   rbx
    ret

; write_int(edi = signed number)
write_int:
    test  edi, edi
    jns   write_num                 ; non-negative: tail call
    push  rbx
    mov   ebx, edi
    say   minus
    mov   edi, ebx
    neg   edi                       ; -2147483648 becomes 0x80000000, which is right when read as unsigned
    pop   rbx
    jmp   write_num

_start:
.again:
    say   ask
    mov   rdi, line
    mov   esi, 32
    call  read_line
    cmp   rax, -1
    je    .quit
    mov   rdi, line
    mov   rsi, rax
    call  parse_int
    test  edx, edx
    jz    .valid
    cmp   edx, 1
    je    .e1
    cmp   edx, 2
    je    .e2
    say   bad3
    jmp   .again
.e1:
    say   bad1
    jmp   .again
.e2:
    say   bad2
    jmp   .again
.valid:
    mov   r12d, eax
    say   ok_msg
    mov   edi, r12d
    call  write_int
    say   nl
    jmp   .again
.quit:
    say   nl
    mov   eax, 60
    xor   edi, edi
    syscall
