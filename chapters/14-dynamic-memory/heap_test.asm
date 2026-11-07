# heap_test.asm - tests for the allocator: each line prints "ok" or "FAIL" for one promise of its contract.
# Build: make    Run: ./heap_test
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "heap.inc"

.data
defstr ok_text, "ok    "
defstr bad_text, "FAIL  "
defstr t1, "a new block is all zeros\n"
defstr t2, "a block can be written and read back\n"
defstr t3, "the pointer is 16-byte aligned\n"
defstr t4, "usable size is at least what was asked\n"
defstr t5, "growing keeps the old contents\n"
defstr t6, "growing gives zeros after the old contents\n"
defstr t7, "shrinking keeps the bytes that fit\n"
defstr t8, "resize of 0 (no old block) works like alloc\n"
defstr t9, "freeing 0 is allowed\n"
defstr t10, "an absurd size fails with 0, not a crash\n"
defstr t11, "after a failed resize the old block is intact\n"
defstr t12, "10000 allocate/free pairs work (no leak of address space)\n"

.text
# report(eax = 1 if passed, rdi = text, esi = length)
report:
    push  r12
    push  r13
    mov   r12, rdi
    mov   r13d, esi
    test  eax, eax
    jz    .Lreport_bad
    say   ok_text
    jmp   .Lreport_rest
.Lreport_bad:
    say   bad_text
.Lreport_rest:
    mov   rdi, r12
    mov   esi, r13d
    call  write_buf
    pop   r13
    pop   r12
    ret

.macro result name   # result NAME : report on the test whose line is NAME (eax = pass flag)
    mov   rdi, offset \name
    mov   esi, offset \name\()_len
    call  report
.endm

_start:
    push  rbp
    mov   rbp, rsp
# ---- t1: zeros, t3: alignment, t4: usable
    mov   edi, 100
    call  mem_alloc
    mov   rbx, rax                  # rbx = the block
    xor   r12d, r12d                # r12 = 1 while everything is zero
    mov   eax, 1
    xor   ecx, ecx
.L_start_zero:
    cmp   byte ptr [rbx + rcx], 0
    je    .L_start_z_ok
    xor   eax, eax
.L_start_z_ok:
    inc   ecx
    cmp   ecx, 100
    jb    .L_start_zero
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
# ---- t2: write and read back
    xor   ecx, ecx
.L_start_fill:
    lea   eax, [rcx + 1]
    mov   [rbx + rcx], al           # bytes 1, 2, 3, ... 100
    inc   ecx
    cmp   ecx, 100
    jb    .L_start_fill
    mov   eax, 1
    xor   ecx, ecx
.L_start_check:
    lea   edx, [rcx + 1]
    cmp   [rbx + rcx], dl
    je    .L_start_c_ok
    xor   eax, eax
.L_start_c_ok:
    inc   ecx
    cmp   ecx, 100
    jb    .L_start_check
    result t2
# ---- t5/t6: grow to 20000 bytes (more than one page)
    mov   rdi, rbx
    mov   esi, 20000
    call  mem_resize
    mov   rbx, rax                  # the block may have moved: use the NEW address from now on
    mov   eax, 1
    xor   ecx, ecx
.L_start_old:
    lea   edx, [rcx + 1]
    cmp   [rbx + rcx], dl
    je    .L_start_o_ok
    xor   eax, eax
.L_start_o_ok:
    inc   ecx
    cmp   ecx, 100
    jb    .L_start_old
    result t5
    mov   eax, 1
    mov   ecx, 100
.L_start_newz:
    cmp   byte ptr [rbx + rcx], 0
    je    .L_start_nz_ok
    xor   eax, eax
.L_start_nz_ok:
    inc   ecx
    cmp   ecx, 20000
    jb    .L_start_newz
    result t6
# ---- t7: shrink to 10 bytes
    mov   rdi, rbx
    mov   esi, 10
    call  mem_resize
    mov   rbx, rax
    mov   eax, 1
    xor   ecx, ecx
.L_start_small:
    lea   edx, [rcx + 1]
    cmp   [rbx + rcx], dl
    je    .L_start_s_ok
    xor   eax, eax
.L_start_s_ok:
    inc   ecx
    cmp   ecx, 10
    jb    .L_start_small
    result t7
# ---- t11: a failed resize leaves the old block intact (block is `rbx`, 10 bytes of 1..10)
    mov   rdi, rbx
    mov   rsi, 1 << 47              # far more than the address space
    call  mem_resize
    mov   r12, rax                  # must be 0
    mov   eax, 1
    test  r12, r12
    jz    .L_start_f_zero
    xor   eax, eax
.L_start_f_zero:
    cmp   byte ptr [rbx], 1
    je    .L_start_f_b1
    xor   eax, eax
.L_start_f_b1:
    cmp   byte ptr [rbx + 9], 10
    je    .L_start_f_b2
    xor   eax, eax
.L_start_f_b2:
    result t11
    mov   rdi, rbx
    call  mem_free
# ---- t8: resize with no old block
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
# ---- t9: free(0)
    xor   edi, edi
    call  mem_free
    mov   eax, 1                    # reaching this line without a crash is the test
    result t9
# ---- t10: absurd size
    mov   rdi, 1 << 47
    call  mem_alloc
    test  rax, rax
    sete  al
    movzx eax, al
    result t10
# ---- t12: many alloc/free pairs
    xor   r12d, r12d
    mov   r13d, 1                   # still ok?
.L_start_many:
    mov   edi, 5000
    call  mem_alloc
    test  rax, rax
    jnz   .L_start_m_ok
    xor   r13d, r13d
    jmp   .L_start_m_done
.L_start_m_ok:
    mov   byte ptr [rax], 7
    mov   rdi, rax
    call  mem_free
    inc   r12d
    cmp   r12d, 10000
    jb    .L_start_many
.L_start_m_done:
    mov   eax, r13d
    result t12
    mov   eax, 60
    xor   edi, edi
    syscall
