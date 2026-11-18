# Independent challenge: a POSTFIX (reverse Polish) calculator, with a stack. Tokens are separated by spaces:
#     numbers push themselves; + - * pop two numbers b, a (b is on top), compute a OP b, and push the result.
#     "3 4 + 2 *" means (3 + 4) * 2 = 14. No parentheses and no precedence rules are needed: the order of
#     the tokens says everything, which is why calculators and virtual machines like this form.
# One line in, one line out. Numbers are unsigned 32-bit. Errors stop the line:
#   "stack underflow" (an operator with fewer than two numbers), "bad token", "negative result" (a - b with a < b),
#   "overflow" (a result above 4294967295), "empty expression", "too many values" (more than one value left).
# Build: llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I ../../../projects/ose-character-manager/lib/ challenge-postfix.asm -o x.o && ld -o x x.o
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "vec.inc"

.data
defstr e_under, "stack underflow\n"
defstr e_bad, "bad token\n"
defstr e_neg, "negative result\n"
defstr e_over, "overflow\n"
defstr e_empty, "empty expression\n"
defstr e_many, "too many values\n"
defstr e_long, "line too long (255 characters at most)\n"
defstr m_nl, "\n"

.bss
stack:  .skip vec_size              # a vec of dwords
line:   .skip 256

.text
# evaluate(rdi = line, rsi = length): print the value of the expression, or the first error
evaluate:
    push  rbp
    mov   rbp, rsp
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    sub   rsp, 16                   # [rsp], [rsp + 4]: scratch dwords
    mov   r12, rdi
    mov   r13, rsi
    mov   rdi, offset stack
    mov   esi, 4
    call  vec_init
    xor   ebx, ebx                  # index into the line
.Levaluate_skip:
    cmp   rbx, r13
    jae   .Levaluate_finish
    cmp   byte ptr [r12 + rbx], ' '
    jne   .Levaluate_token
    inc   rbx
    jmp   .Levaluate_skip
.Levaluate_token:
    mov   r14, rbx                  # token start
.Levaluate_scan:
    inc   rbx
    cmp   rbx, r13
    jae   .Levaluate_have
    cmp   byte ptr [r12 + rbx], ' '
    jne   .Levaluate_scan
.Levaluate_have:
    mov   r15, rbx
    sub   r15, r14                  # token length
    cmp   r15, 1
    jne   .Levaluate_number
    movzx eax, byte ptr [r12 + r14]
    cmp   al, '+'
    je    .Levaluate_operator
    cmp   al, '-'
    je    .Levaluate_operator
    cmp   al, '*'
    je    .Levaluate_operator
.Levaluate_number:
    lea   rdi, [r12 + r14]
    mov   rsi, r15
    call  parse_uint
    test  edx, edx
    jnz   .Levaluate_bad
    mov   [rsp], eax
    mov   rdi, offset stack
    lea   rsi, [rsp]
    call  vec_push
    jmp   .Levaluate_skip
.Levaluate_operator:
    mov   r14b, al                  # the operator character
    mov   rdi, offset stack
    lea   rsi, [rsp]
    call  vec_pop                   # b = the top
    test  eax, eax
    jz    .Levaluate_under
    mov   r15d, [rsp]               # b
    mov   rdi, offset stack
    lea   rsi, [rsp]
    call  vec_pop                   # a = the next one down
    test  eax, eax
    jz    .Levaluate_under
    mov   eax, [rsp]                # a
    cmp   r14b, '+'
    je    .Levaluate_add
    cmp   r14b, '-'
    je    .Levaluate_sub
    mul   r15d                      # edx:eax = a * b
    test  edx, edx
    jnz   .Levaluate_over
    jmp   .Levaluate_push_result
.Levaluate_add:
    add   eax, r15d
    jc    .Levaluate_over
    jmp   .Levaluate_push_result
.Levaluate_sub:
    sub   eax, r15d
    jb    .Levaluate_neg            # borrow: a < b
.Levaluate_push_result:
    mov   [rsp], eax
    mov   rdi, offset stack
    lea   rsi, [rsp]
    call  vec_push
    jmp   .Levaluate_skip
.Levaluate_finish:
    mov   eax, [rip + stack + vec.len]
    cmp   eax, 1
    jb    .Levaluate_empty
    ja    .Levaluate_many
    mov   rax, [rip + stack + vec.data]
    mov   edi, [rax]
    call  write_num
    say   m_nl
    jmp   .Levaluate_done
.Levaluate_under:
    say   e_under
    jmp   .Levaluate_done
.Levaluate_bad:
    say   e_bad
    jmp   .Levaluate_done
.Levaluate_neg:
    say   e_neg
    jmp   .Levaluate_done
.Levaluate_over:
    say   e_over
    jmp   .Levaluate_done
.Levaluate_empty:
    say   e_empty
    jmp   .Levaluate_done
.Levaluate_many:
    say   e_many
.Levaluate_done:
    mov   rdi, offset stack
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
.L_start_read:
    mov   rdi, offset line
    mov   esi, 255
    call  read_line
    cmp   rax, -1
    je    .L_start_exit
    test  edx, edx
    jnz   .L_start_too_long
    mov   rdi, offset line
    mov   rsi, rax
    call  evaluate
    jmp   .L_start_read
.L_start_too_long:
    say   e_long
    jmp   .L_start_read
.L_start_exit:
    mov   eax, 60
    xor   edi, edi
    syscall
