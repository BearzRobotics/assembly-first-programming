; Exercise 2: a "bump allocator" on brk. bump_alloc(size) moves the program break up by `size` (rounded up to a
; multiple of 16) and returns the OLD break: the start of the new space. There is no free; memory is only handed out.
; (This is how an "arena" works: everything is released together, by moving the break back, or by exiting.)
default rel
global _start
%include "io.inc"

section .data
defstr s_diff1, "second block starts "
defstr s_diff1b, "third block starts "
defstr s_diff2, " bytes after the first (asked for 10, got 16)", 10
defstr s_diff3, " bytes after the second (asked for 100, got 112)", 10
defstr s_data,  "the three blocks hold: "
defstr s_sp,    " "
defstr s_nl,    10
defstr s_fail,  "a huge request returned 0 (no memory)", 10

section .text
; bump_alloc(rdi = size) -> rax = address of `size` usable bytes, or 0
bump_alloc:
    add   rdi, 15
    and   rdi, -16                  ; round up to a multiple of 16
    mov   r8, rdi                   ; remember the rounded size
    push  r8
    xor   edi, edi
    mov   eax, 12
    syscall                         ; rax = current break
    pop   r8
    mov   r9, rax                   ; r9 = the old break = the block we will hand out
    lea   rdi, [rax + r8]
    mov   eax, 12
    syscall                         ; try to move the break up
    lea   rdx, [r9 + r8]
    cmp   rax, rdx
    jb    .fail                     ; the kernel kept the old break: refused
    mov   rax, r9
    ret
.fail:
    xor   eax, eax
    ret

_start:
    mov   edi, 10
    call  bump_alloc
    mov   r12, rax
    mov   edi, 100
    call  bump_alloc
    mov   r13, rax
    mov   edi, 1
    call  bump_alloc
    mov   r14, rax
    mov   byte [r12], 7
    mov   byte [r13], 8
    mov   byte [r14], 9
    say   s_diff1
    mov   rax, r13
    sub   rax, r12
    mov   edi, eax
    call  write_num
    say   s_diff2
    say   s_diff1b
    mov   rax, r14
    sub   rax, r13
    mov   edi, eax
    call  write_num
    say   s_diff3
    say   s_data
    movzx edi, byte [r12]
    call  write_num
    say   s_sp
    movzx edi, byte [r13]
    call  write_num
    say   s_sp
    movzx edi, byte [r14]
    call  write_num
    say   s_nl
    mov   rdi, 1 << 46
    call  bump_alloc
    test  rax, rax
    jnz   .exit
    say   s_fail
.exit:
    mov   eax, 60
    xor   edi, edi
    syscall
