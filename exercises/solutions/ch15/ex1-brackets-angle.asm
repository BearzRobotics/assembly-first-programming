; Exercise 1: brackets.asm with a fourth pair, < >. (Two new openers and closers in the compare chains; nothing else.)
; Original header follows.
; brackets.asm - a STACK in action: are the brackets ( ) [ ] { } in each input line properly matched?
; Rule: every closer must match the most recent opener that is still open. "Most recent first" is exactly
; what a stack (last in, first out) provides: push each opener; at each closer, pop and compare.
; Other characters are ignored. Positions count from 1.
; Build: make    Run: printf '([]{})\n([)]\n' | ./brackets
default rel
global _start
%include "io.inc"
%include "vec.inc"

section .data
defstr m_ok,        "balanced", 10
defstr m_nb,        "not balanced: "
defstr m_unexp,     "unexpected '"
defstr m_at,        "' at position "
defstr m_never,     " is never closed", 10
defstr m_q,         "'"
defstr m_nomatch,   " does not match '"
defstr m_from,      "' from position "
defstr m_long,      "line too long (255 characters at most)", 10
defstr m_nl,        10

section .bss
stack:  resb vec_size               ; the stack: a vec of 8-byte entries { position (dword), character (dword) }
line:   resb 256
chbuf:  resb 1

section .text
; put_char(edi = character): print one character
put_char:
    mov   [chbuf], dil
    mov   rdi, chbuf
    mov   esi, 1
    jmp   write_buf

; check_line(rdi = line, rsi = length): print the verdict for one line
check_line:
    push  rbp
    mov   rbp, rsp
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    sub   rsp, 16                   ; [rsp] = one entry: position at +0, character at +4
    mov   r12, rdi
    mov   r13, rsi
    mov   rdi, stack
    mov   esi, 8
    call  vec_init
    xor   ebx, ebx                  ; i = index of the current character
.next:
    cmp   rbx, r13
    jae   .end
    movzx r14d, byte [r12 + rbx]
    cmp   r14b, '('
    je    .open
    cmp   r14b, '['
    je    .open
    cmp   r14b, '{'
    je    .open
    cmp   r14b, '<'
    je    .open
    mov   r15d, '('                 ; r15d = the opener this closer must match
    cmp   r14b, ')'
    je    .close
    mov   r15d, '['
    cmp   r14b, ']'
    je    .close
    mov   r15d, '{'
    cmp   r14b, '}'
    je    .close
    mov   r15d, '<'
    cmp   r14b, '>'
    je    .close
    jmp   .advance                  ; not a bracket: ignore
.open:
    lea   eax, [rbx + 1]
    mov   [rsp], eax                ; the position
    mov   [rsp + 4], r14d           ; the character
    mov   rdi, stack
    lea   rsi, [rsp]
    call  vec_push                  ; PUSH
    jmp   .advance
.close:
    mov   rdi, stack
    lea   rsi, [rsp]
    call  vec_pop                   ; POP the most recent open opener
    test  eax, eax
    jz    .unexpected               ; nothing open: this closer has no opener
    cmp   [rsp + 4], r15d
    jne   .mismatch
.advance:
    inc   rbx
    jmp   .next
.unexpected:
    say   m_nb
    say   m_unexp
    mov   edi, r14d
    call  put_char
    say   m_at
    lea   edi, [rbx + 1]
    call  write_num
    say   m_nl
    jmp   .done
.mismatch:
    say   m_nb
    say   m_q
    mov   edi, r14d
    call  put_char
    say   m_at
    lea   edi, [rbx + 1]
    call  write_num
    say   m_nomatch
    mov   edi, [rsp + 4]
    call  put_char
    say   m_from
    mov   edi, [rsp]
    call  write_num
    say   m_nl
    jmp   .done
.end:
    mov   eax, [stack + vec.len]
    test  eax, eax
    jz    .balanced
    mov   rdi, stack
    lea   esi, [rax - 1]
    call  vec_get                   ; the TOP of the stack: the most recent opener still open
    mov   r14d, [rax]               ; its position
    mov   r15d, [rax + 4]           ; its character
    say   m_nb
    say   m_q
    mov   edi, r15d
    call  put_char
    say   m_at
    mov   edi, r14d
    call  write_num
    say   m_never
    jmp   .done
.balanced:
    say   m_ok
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
    je    .exit                     ; end of input
    test  edx, edx
    jnz   .too_long
    mov   rdi, line
    mov   rsi, rax
    call  check_line
    jmp   .read
.too_long:
    say   m_long
    jmp   .read
.exit:
    mov   eax, 60
    xor   edi, edi
    syscall
