; heap_test.asm - tests for the allocator: each line prints "ok" or "FAIL" for one promise of its contract.
; Build: make    Run: ./heap_test
default rel
global _start
%include "io.inc"
%include "heap.inc"

section .data
defstr ok_text,   "ok    "
defstr bad_text,  "FAIL  "
defstr t1, "a new block is all zeros", 10
defstr t2, "a block can be written and read back", 10
defstr t3, "the pointer is 16-byte aligned", 10
defstr t4, "usable size is at least what was asked", 10
defstr t5, "growing keeps the old contents", 10
defstr t6, "growing gives zeros after the old contents", 10
defstr t7, "shrinking keeps the bytes that fit", 10
defstr t8, "resize of 0 (no old block) works like alloc", 10
defstr t9, "freeing 0 is allowed", 10
defstr t10, "an absurd size fails with 0, not a crash", 10
defstr t11, "after a failed resize the old block is intact", 10
defstr t12, "10000 allocate/free pairs work (no leak of address space)", 10

section .text
; report(eax = 1 if passed, rdi = text, esi = length)
report:
    push  r12
    push  r13
    mov   r12, rdi
    mov   r13d, esi
    test  eax, eax
    jz    .bad
    say   ok_text
    jmp   .rest
.bad:
    say   bad_text
.rest:
    mov   rdi, r12
    mov   esi, r13d
    call  write_buf
    pop   r13
    pop   r12
    ret

%macro result 1                     ; result NAME : report on the test whose line is NAME (eax = pass flag)
    mov   rdi, %1
    mov   esi, %1_len
    call  report
%endmacro

_start:
    push  rbp
    mov   rbp, rsp
    ; ---- t1: zeros, t3: alignment, t4: usable
    mov   edi, 100
    call  mem_alloc
    mov   rbx, rax                  ; rbx = the block
    xor   r12d, r12d                ; r12 = 1 while everything is zero
    mov   eax, 1
    xor   ecx, ecx
.zero:
    cmp   byte [rbx + rcx], 0
    je    .z_ok
    xor   eax, eax
.z_ok:
    inc   ecx
    cmp   ecx, 100
    jb    .zero
    result t1
    mov   eax, ebx
    and   eax, 15
    sete  al
    movzx eax, al
    result t3
    mov   rdi, rbx
    call  mem_usable
    cmp   rax, 100
    setae al
    movzx eax, al
    result t4
    ; ---- t2: write and read back
    xor   ecx, ecx
.fill:
    lea   eax, [rcx + 1]
    mov   [rbx + rcx], al           ; bytes 1, 2, 3, ... 100
    inc   ecx
    cmp   ecx, 100
    jb    .fill
    mov   eax, 1
    xor   ecx, ecx
.check:
    lea   edx, [rcx + 1]
    cmp   [rbx + rcx], dl
    je    .c_ok
    xor   eax, eax
.c_ok:
    inc   ecx
    cmp   ecx, 100
    jb    .check
    result t2
    ; ---- t5/t6: grow to 20000 bytes (more than one page)
    mov   rdi, rbx
    mov   esi, 20000
    call  mem_resize
    mov   rbx, rax                  ; the block may have moved: use the NEW address from now on
    mov   eax, 1
    xor   ecx, ecx
.old:
    lea   edx, [rcx + 1]
    cmp   [rbx + rcx], dl
    je    .o_ok
    xor   eax, eax
.o_ok:
    inc   ecx
    cmp   ecx, 100
    jb    .old
    result t5
    mov   eax, 1
    mov   ecx, 100
.newz:
    cmp   byte [rbx + rcx], 0
    je    .nz_ok
    xor   eax, eax
.nz_ok:
    inc   ecx
    cmp   ecx, 20000
    jb    .newz
    result t6
    ; ---- t7: shrink to 10 bytes
    mov   rdi, rbx
    mov   esi, 10
    call  mem_resize
    mov   rbx, rax
    mov   eax, 1
    xor   ecx, ecx
.small:
    lea   edx, [rcx + 1]
    cmp   [rbx + rcx], dl
    je    .s_ok
    xor   eax, eax
.s_ok:
    inc   ecx
    cmp   ecx, 10
    jb    .small
    result t7
    ; ---- t11: a failed resize leaves the old block intact (block is `rbx`, 10 bytes of 1..10)
    mov   rdi, rbx
    mov   rsi, 1 << 47              ; far more than the address space
    call  mem_resize
    mov   r12, rax                  ; must be 0
    mov   eax, 1
    test  r12, r12
    jz    .f_zero
    xor   eax, eax
.f_zero:
    cmp   byte [rbx], 1
    je    .f_b1
    xor   eax, eax
.f_b1:
    cmp   byte [rbx + 9], 10
    je    .f_b2
    xor   eax, eax
.f_b2:
    result t11
    mov   rdi, rbx
    call  mem_free
    ; ---- t8: resize with no old block
    xor   edi, edi
    mov   esi, 64
    call  mem_resize
    mov   rbx, rax
    test  rax, rax
    setnz al
    movzx eax, al
    result t8
    mov   rdi, rbx
    call  mem_free
    ; ---- t9: free(0)
    xor   edi, edi
    call  mem_free
    mov   eax, 1                    ; reaching this line without a crash is the test
    result t9
    ; ---- t10: absurd size
    mov   rdi, 1 << 47
    call  mem_alloc
    test  rax, rax
    sete  al
    movzx eax, al
    result t10
    ; ---- t12: many alloc/free pairs
    xor   r12d, r12d
    mov   r13d, 1                   ; still ok?
.many:
    mov   edi, 5000
    call  mem_alloc
    test  rax, rax
    jnz   .m_ok
    xor   r13d, r13d
    jmp   .m_done
.m_ok:
    mov   byte [rax], 7
    mov   rdi, rax
    call  mem_free
    inc   r12d
    cmp   r12d, 10000
    jb    .many
.m_done:
    mov   eax, r13d
    result t12
    mov   eax, 60
    xor   edi, edi
    syscall
