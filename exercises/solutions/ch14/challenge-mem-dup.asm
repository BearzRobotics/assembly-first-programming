; Challenge: mem_dup(rdi = source, rsi = length) -> rax = a NEW heap block holding a copy of the bytes, or 0.
; The caller owns the copy and must mem_free it. Changing the copy must not change the original.
default rel
global _start
%include "io.inc"
%include "heap.inc"

section .data
original: db "Brannoc"
ORIG_LEN equ $ - original
defstr s_orig, "original: "
defstr s_copy, "copy:     "
defstr s_nl, 10
defstr s_oom, "mem_dup failed", 10

section .text
mem_dup:
    push  rbx
    push  r12
    mov   rbx, rdi                  ; source
    mov   r12, rsi                  ; length
    mov   rdi, rsi
    call  mem_alloc
    test  rax, rax
    jz    .out                      ; no memory: return 0 and let the caller deal with it
    mov   rdi, rax
    mov   rsi, rbx
    mov   rcx, r12
    cld
    push  rax                       ; rep movsb moves rdi, so keep the start of the copy
    rep movsb
    pop   rax
.out:
    pop   r12
    pop   rbx
    ret

_start:
    mov   rdi, original
    mov   esi, ORIG_LEN
    call  mem_dup
    test  rax, rax
    jz    .oom
    mov   rbx, rax
    mov   byte [rbx], 'F'           ; change the copy: "Brannoc" -> "Frannoc"
    say   s_orig
    mov   rdi, original
    mov   esi, ORIG_LEN
    call  write_buf
    say   s_nl
    say   s_copy
    mov   rdi, rbx
    mov   esi, ORIG_LEN
    call  write_buf
    say   s_nl
    mov   rdi, rbx
    call  mem_free
    mov   eax, 60
    xor   edi, edi
    syscall
.oom:
    say   s_oom
    mov   eax, 60
    mov   edi, 1
    syscall
