# ex4-growth.asm - Chapter 19, guided exercise 4: when the pool grows, slot ADDRESSES change and HANDLES do not.
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "pool.inc"

.data
defstr m_cap, "capacity: "
defstr m_moved, "slot 0 moved: "
defstr m_yes, "yes\n"
defstr m_no, "no\n"
defstr m_still, "handle 0 still reads: "
defstr m_nl, "\n"

.bss
pool: .skip pool_size
handles: .skip 8 * 8

.text
_start:
    lea   rdi, [rip + pool]
    mov   esi, 16
    mov   edx, 4
    call  pool_init
    xor   ebx, ebx
.L_start_fill:                      # four slots: the pool is now full
    lea   rdi, [rip + pool]
    call  pool_alloc
    lea   rcx, [rip + handles]
    mov   [rcx + rbx*8], rax
    lea   eax, [rbx + 100]
    mov   [rdx], eax                # slot i holds 100 + i
    inc   ebx
    cmp   ebx, 4
    jb    .L_start_fill
    say   m_cap
    mov   edi, [rip + pool + pool.cap]
    call  write_num
    say   m_nl
    lea   rdi, [rip + pool]
    mov   rsi, [rip + handles]
    call  pool_get
    mov   r12, rax                  # a POINTER to slot 0: the thing you must not keep
    lea   rdi, [rip + pool]
    call  pool_alloc                # the fifth: the pool is full, so it grows
    test  rax, rax
    jz    .L_start_exit
    say   m_cap
    mov   edi, [rip + pool + pool.cap]
    call  write_num
    say   m_nl
    lea   rdi, [rip + pool]
    mov   rsi, [rip + handles]
    call  pool_get                  # the HANDLE still finds slot 0
    mov   r13, rax
    say   m_moved
    cmp   r13, r12
    je    .L_start_same
    say   m_yes
    jmp   .L_start_value
.L_start_same:
    say   m_no
.L_start_value:
    say   m_still
    mov   edi, [r13]
    call  write_num
    say   m_nl
.L_start_exit:
    xor   edi, edi
    mov   eax, 60
    syscall
