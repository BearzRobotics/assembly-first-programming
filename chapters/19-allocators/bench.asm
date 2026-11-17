# bench.asm - the same job with three allocators: N objects of 56 bytes (the size of one removed character, Chapter 16's undo entry).
#   MODE 0: the heap of Chapter 14 (mem_alloc / mem_free: one mmap and one munmap per object)
#   MODE 1: an arena (arena_alloc; "freeing" everything is one arena_reset)
#   MODE 2: a pool with generational handles (pool_alloc / pool_get / pool_free)
# The job: allocate N objects, store the number i in object i, add the numbers up by looking each object up again, release all.
# It prints deterministic facts (the checksum, how many mmap calls, how many bytes were mapped) and, on a line of its own, the time.
# Build: make    Run: ./bench_heap  ./bench_arena  ./bench_pool
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "heap.inc"
.include "arena.inc"
.include "pool.inc"

.ifndef N
.equ N, 20000
.endif
.ifndef MODE
.equ MODE, 0
.endif
.equ OBJ, 56

.data
.if MODE == 0
defstr m_mode, "mode: heap\n"
.elseif MODE == 1
defstr m_mode, "mode: arena\n"
.else
defstr m_mode, "mode: pool\n"
.endif
defstr m_objects, "objects: "
defstr m_check, "checksum: "
defstr m_maps, "mmap calls: "
defstr m_bytes, "bytes mapped: "
defstr m_time, "time: "
defstr m_us, " us\n"
defstr m_fail, "out of memory\n"
defstr m_nl, "\n"

.bss
refs:   .skip N * 8                 # one reference per object: a pointer (heap, arena) or a handle (pool)
arena:  .skip arena_size
pool:   .skip pool_size
ts:     .skip 16

.text
# now_ns() -> rax = time in nanoseconds (CLOCK_MONOTONIC); system call 228 is clock_gettime
now_ns:
    mov   eax, 228
    mov   edi, 1
    lea   rsi, [rip + ts]
    syscall
    mov   rax, [rip + ts]
    imul  rax, rax, 1000000000
    add   rax, [rip + ts + 8]
    ret

_start:
    call  now_ns
    mov   r15, rax                  # the start time
.if MODE == 1
    lea   rdi, [rip + arena]
    mov   esi, N * OBJ
    call  arena_init
    test  rax, rax
    jnz   .L_start_fail
.elseif MODE == 2
    lea   rdi, [rip + pool]
    mov   esi, OBJ
    mov   edx, 4
    call  pool_init
    test  rax, rax
    jnz   .L_start_fail
.endif
    xor   ebx, ebx
.L_start_alloc:
.if MODE == 0
    mov   edi, OBJ
    call  mem_alloc
    test  rax, rax
    jz    .L_start_fail
    mov   [refs + rbx*8], rax
    mov   [rax], ebx
.elseif MODE == 1
    lea   rdi, [rip + arena]
    mov   esi, OBJ
    mov   edx, 8
    call  arena_alloc
    test  rax, rax
    jz    .L_start_fail
    mov   [refs + rbx*8], rax
    mov   [rax], ebx
.else
    lea   rdi, [rip + pool]
    call  pool_alloc
    test  rax, rax
    jz    .L_start_fail
    mov   [refs + rbx*8], rax
    mov   [rdx], ebx
.endif
    inc   ebx
    cmp   ebx, N
    jb    .L_start_alloc
    xor   ebx, ebx
    xor   r12d, r12d                # the checksum
    xor   r13d, r13d                # bytes mapped (heap only: the sum of the mappings)
.L_start_sum:
.if MODE == 2
    lea   rdi, [rip + pool]
    mov   rsi, [refs + rbx*8]
    call  pool_get
.else
    mov   rax, [refs + rbx*8]
.endif
.if MODE == 0
    add   r13, [rax - 16]           # the header of the block holds the length of its mapping
.endif
    mov   eax, [rax]
    add   r12, rax
    inc   ebx
    cmp   ebx, N
    jb    .L_start_sum
.if MODE == 0
    xor   ebx, ebx
.L_start_release:
    mov   rdi, [refs + rbx*8]
    call  mem_free
    inc   ebx
    cmp   ebx, N
    jb    .L_start_release
    mov   r14d, N                   # mmap calls: one per object
.elseif MODE == 1
    lea   rdi, [rip + arena]
    call  arena_reset
    mov   r13, [rip + arena + arena.cap]
    mov   r14d, 1
.else
    xor   ebx, ebx
.L_start_release:
    lea   rdi, [rip + pool]
    mov   rsi, [refs + rbx*8]
    call  pool_free
    inc   ebx
    cmp   ebx, N
    jb    .L_start_release
    mov   eax, [rip + pool + pool.cap]
    imul  rax, rax, OBJ
    add   rax, 4095
    and   rax, -4096
    mov   ecx, [rip + pool + pool.cap]
    shl   rcx, 2
    add   rcx, 4095
    and   rcx, -4096
    lea   r13, [rax + rcx]          # the slot array plus the generation array, each a whole number of pages
    mov   r14d, [rip + pool + pool.maps]
.endif
    call  now_ns
    sub   rax, r15
    xor   edx, edx
    mov   ecx, 1000
    div   rcx
    mov   r15, rax                  # microseconds
    say   m_mode
    say   m_objects
    mov   edi, N
    call  write_num
    say   m_nl
    say   m_check
    mov   edi, r12d
    call  write_num
    say   m_nl
    say   m_maps
    mov   edi, r14d
    call  write_num
    say   m_nl
    say   m_bytes
    mov   edi, r13d
    call  write_num
    say   m_nl
    say   m_time
    mov   edi, r15d
    call  write_num
    say   m_us
    xor   edi, edi
    mov   eax, 60
    syscall
.L_start_fail:
    say   m_fail
    mov   edi, 1
    mov   eax, 60
    syscall
