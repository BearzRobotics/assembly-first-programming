; Exercise 3: a POSTFIX (reverse Polish) calculator, with a stack. Tokens are separated by spaces:
;     numbers push themselves; + - * pop two numbers b, a (b is on top), compute a OP b, and push the result.
;     "3 4 + 2 *" means (3 + 4) * 2 = 14. No parentheses and no precedence rules are needed: the order of
;     the tokens says everything, which is why calculators and virtual machines like this form.
; One line in, one line out. Numbers are unsigned 32-bit. Errors stop the line:
;   "stack underflow" (an operator with fewer than two numbers), "bad token", "negative result" (a - b with a < b),
;   "overflow" (a result above 4294967295), "empty expression", "too many values" (more than one value left).
; Build: nasm -f elf64 -I ../../../projects/ose-character-manager/lib/ ex3-postfix.asm -o x.o && ld -o x x.o
default rel
global _start
%include "io.inc"
%include "vec.inc"

section .data
defstr e_under,  "stack underflow", 10
defstr e_bad,    "bad token", 10
defstr e_neg,    "negative result", 10
defstr e_over,   "overflow", 10
defstr e_empty,  "empty expression", 10
defstr e_many,   "too many values", 10
defstr e_long,   "line too long (255 characters at most)", 10
defstr m_nl,     10

section .bss
stack: resb vec_size                ; a vec of dwords
line:  resb 256

section .text
; evaluate(rdi = line, rsi = length): print the value of the expression, or the first error
evaluate:
    push  rbp
    mov   rbp, rsp
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    sub   rsp, 16                   ; [rsp], [rsp + 4]: scratch dwords
    mov   r12, rdi
    mov   r13, rsi
    mov   rdi, stack
    mov   esi, 4
    call  vec_init
    xor   ebx, ebx                  ; index into the line
.skip:
    cmp   rbx, r13
    jae   .finish
    cmp   byte [r12 + rbx], ' '
    jne   .token
    inc   rbx
    jmp   .skip
.token:
    mov   r14, rbx                  ; token start
.scan:
    inc   rbx
    cmp   rbx, r13
    jae   .have
    cmp   byte [r12 + rbx], ' '
    jne   .scan
.have:
    mov   r15, rbx
    sub   r15, r14                  ; token length
    cmp   r15, 1
    jne   .number
    movzx eax, byte [r12 + r14]
    cmp   al, '+'
    je    .operator
    cmp   al, '-'
    je    .operator
    cmp   al, '*'
    je    .operator
.number:
    lea   rdi, [r12 + r14]
    mov   rsi, r15
    call  parse_uint
    test  edx, edx
    jnz   .bad
    mov   [rsp], eax
    mov   rdi, stack
    lea   rsi, [rsp]
    call  vec_push
    jmp   .skip
.operator:
    mov   r14b, al                  ; the operator character
    mov   rdi, stack
    lea   rsi, [rsp]
    call  vec_pop                   ; b = the top
    test  eax, eax
    jz    .under
    mov   r15d, [rsp]               ; b
    mov   rdi, stack
    lea   rsi, [rsp]
    call  vec_pop                   ; a = the next one down
    test  eax, eax
    jz    .under
    mov   eax, [rsp]                ; a
    cmp   r14b, '+'
    je    .add
    cmp   r14b, '-'
    je    .sub
    mul   r15d                      ; edx:eax = a * b
    test  edx, edx
    jnz   .over
    jmp   .push_result
.add:
    add   eax, r15d
    jc    .over
    jmp   .push_result
.sub:
    sub   eax, r15d
    jb    .neg                      ; borrow: a < b
.push_result:
    mov   [rsp], eax
    mov   rdi, stack
    lea   rsi, [rsp]
    call  vec_push
    jmp   .skip
.finish:
    mov   eax, [stack + vec.len]
    cmp   eax, 1
    jb    .empty
    ja    .many
    mov   rax, [stack + vec.data]
    mov   edi, [rax]
    call  write_num
    say   m_nl
    jmp   .done
.under:
    say   e_under
    jmp   .done
.bad:
    say   e_bad
    jmp   .done
.neg:
    say   e_neg
    jmp   .done
.over:
    say   e_over
    jmp   .done
.empty:
    say   e_empty
    jmp   .done
.many:
    say   e_many
.done:
    mov   rdi, stack
    call  vec_free
    add   rsp, 16
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    pop   rbp
    ret

_start:
.read:
    mov   rdi, line
    mov   esi, 255
    call  read_line
    cmp   rax, -1
    je    .exit
    test  edx, edx
    jnz   .too_long
    mov   rdi, line
    mov   rsi, rax
    call  evaluate
    jmp   .read
.too_long:
    say   e_long
    jmp   .read
.exit:
    mov   eax, 60
    xor   edi, edi
    syscall
