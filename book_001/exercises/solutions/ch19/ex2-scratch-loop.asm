# ex2-scratch-loop.asm - Chapter 19, guided exercise 2: scratch regions with arena_mark / arena_release.
# One 4096-byte arena. Each of 1000 iterations needs 100 bytes (aligned to 4) and 50 bytes of scratch space.
#   Part A releases the scratch to a mark at the end of every iteration: the arena never holds more than one iteration's worth.
#   Part B never releases: the same loop runs until the arena is full.
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "arena.inc"

.data
defstr m_a, "with mark/release: "
defstr m_b, "without release: out of memory after "
defstr m_iter, " iterations, peak "
defstr m_iter2, " iterations\n"
defstr m_nl, "\n"

.bss
arena: .skip arena_size

.text
# scratch_work(): one iteration's allocations; rax = 0 if they fit, -1 if not
scratch_work:
    sub   rsp, 8
    lea   rdi, [rip + arena]
    mov   esi, 100
    mov   edx, 4
    call  arena_alloc
    test  rax, rax
    jz    .Lscratch_work_fail
    mov   dword ptr [rax], 0x12345678       # use it
    lea   rdi, [rip + arena]
    mov   esi, 50
    mov   edx, 1
    call  arena_alloc
    test  rax, rax
    jz    .Lscratch_work_fail
    mov   byte ptr [rax], 7
    xor   eax, eax
    add   rsp, 8
    ret
.Lscratch_work_fail:
    mov   rax, -1
    add   rsp, 8
    ret

_start:
    lea   rdi, [rip + arena]
    mov   esi, 4096
    call  arena_init
    xor   ebx, ebx
.L_start_a:
    lea   rdi, [rip + arena]
    call  arena_mark
    mov   r12, rax                  # the mark: where the cursor is before this iteration's scratch
    call  scratch_work
    test  rax, rax
    jnz   .L_start_a_done           # (does not happen)
    lea   rdi, [rip + arena]
    mov   rsi, r12
    call  arena_release             # everything this iteration allocated is gone
    inc   ebx
    cmp   ebx, 1000
    jb    .L_start_a
.L_start_a_done:
    say   m_a
    mov   edi, ebx
    call  write_num
    say   m_iter
    mov   edi, [rip + arena + arena.peak]
    call  write_num
    say   m_nl
    lea   rdi, [rip + arena]
    call  arena_reset
    xor   ebx, ebx
.L_start_b:
    call  scratch_work
    test  rax, rax
    jnz   .L_start_b_done
    inc   ebx
    cmp   ebx, 1000
    jb    .L_start_b
.L_start_b_done:
    say   m_b
    mov   edi, ebx
    call  write_num
    say   m_iter2
    xor   edi, edi
    mov   eax, 60
    syscall
