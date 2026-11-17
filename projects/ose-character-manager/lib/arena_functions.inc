# arena_functions.inc - the code of the arena allocator (Chapter 19). Include it with  .include "arena.inc".
#
# THE IDEA: ask the kernel once for a big block, then "allocate" by moving a cursor forward. There is no header, no
# free list and no per-object free: you give back EVERYTHING at once (arena_reset) or everything since a MARK
# (arena_release). So the lifetime of every object in the arena is the lifetime of the arena. In return an
# allocation is a few instructions, and a thousand small objects cost one mmap.
#
#   base                                                              base + cap
#   | used ................................... | free ..................... |
#   +-----------------------------------------+-------------------------------+
#   |  A  |pad|     B     |   C   |             ^ cursor (arena.used)
#
# Memory from a fresh mapping is ZERO; after arena_reset or arena_release it holds whatever was there before.
# Conventions: System V AMD64 (arguments rdi, rsi, rdx; result rax). Every function here is a leaf (no calls),
# except that arena_init and arena_destroy make one system call.

.intel_syntax noprefix

.text

# arena_init(rdi = arena, rsi = capacity in bytes) -> rax = 0 on success, -1 if the memory could not be had
# The capacity is rounded up to whole pages (4096 bytes); the kernel commits the pages only when they are touched.
arena_init:
    mov   rax, 1 << 40              # refuse absurd sizes (and 0), so the rounding below cannot overflow
    cmp   rsi, rax
    ja    .Larena_init_fail
    test  rsi, rsi
    jz    .Larena_init_fail
    add   rsi, 4095
    and   rsi, -4096
    push  rdi                       # a system call keeps rdi and rsi, but be explicit: the stack remembers them
    push  rsi
    xor   edi, edi                  # addr = 0: let the kernel choose
    mov   edx, 3                    # PROT_READ | PROT_WRITE
    mov   r10d, 0x22                # MAP_PRIVATE | MAP_ANONYMOUS
    mov   r8, -1                    # fd = -1
    xor   r9d, r9d                  # offset = 0
    mov   eax, 9                    # mmap
    syscall
    pop   rsi
    pop   rdi
    cmp   rax, -4095
    ja    .Larena_init_fail         # -4095 .. -1 as unsigned: an error
    mov   [rdi + arena.base], rax
    mov   [rdi + arena.cap], rsi
    mov   qword ptr [rdi + arena.used], 0
    mov   qword ptr [rdi + arena.peak], 0
    xor   eax, eax
    ret
.Larena_init_fail:
    mov   rax, -1
    ret

# arena_alloc(rdi = arena, rsi = size, rdx = alignment) -> rax = pointer to `size` bytes, or 0 if they do not fit
# The alignment must be a power of two (1, 2, 4, 8, 16, ...); 0 is treated as 1. The pointer is a multiple of it.
arena_alloc:
    mov   ecx, 1
    test  rdx, rdx
    cmovz rdx, rcx                  # alignment 0 means "no requirement"
    lea   rcx, [rdx - 1]            # the mask of the low bits that must be zero
    mov   rax, [rdi + arena.base]
    add   rax, [rdi + arena.used]   # the address of the cursor
    add   rax, rcx
    not   rcx
    and   rax, rcx                  # round UP to a multiple of the alignment: the start of the new block
    mov   r8, rax
    sub   r8, [rdi + arena.base]    # as an offset from the start of the block
    mov   r9, [rdi + arena.cap]
    cmp   r8, r9
    ja    .Larena_alloc_fail        # the padding alone does not fit
    sub   r9, r8                    # bytes left after the padding
    cmp   rsi, r9
    ja    .Larena_alloc_fail
    add   r8, rsi                   # the new cursor
    mov   [rdi + arena.used], r8
    cmp   r8, [rdi + arena.peak]
    jbe   .Larena_alloc_done
    mov   [rdi + arena.peak], r8
.Larena_alloc_done:
    ret
.Larena_alloc_fail:
    xor   eax, eax
    ret

# arena_mark(rdi = arena) -> rax = a MARK: the cursor now. Give it to arena_release to throw away everything after it.
arena_mark:
    mov   rax, [rdi + arena.used]
    ret

# arena_release(rdi = arena, rsi = a mark from arena_mark) -> rax = 0, or -1 if the mark is beyond the cursor
# Everything allocated since the mark is gone: its memory will be handed out again.
arena_release:
    cmp   rsi, [rdi + arena.used]
    ja    .Larena_release_bad
    mov   [rdi + arena.used], rsi
    xor   eax, eax
    ret
.Larena_release_bad:
    mov   rax, -1
    ret

# arena_reset(rdi = arena) -> rax = how many bytes were in use. Everything is released at once.
arena_reset:
    mov   rax, [rdi + arena.used]
    mov   qword ptr [rdi + arena.used], 0
    ret

# arena_trim(rdi = arena, rsi = end) -> rax = 0, or -1 if `end` is not inside the used part of the block
# Moves the cursor back to `end` (an address). Use it on the LAST allocation only: you asked for the most you could
# need, wrote what you wrote, and now give back the rest.
arena_trim:
    sub   rsi, [rdi + arena.base]
    jb    .Larena_trim_bad          # end is below the block
    cmp   rsi, [rdi + arena.used]
    ja    .Larena_trim_bad
    mov   [rdi + arena.used], rsi
    xor   eax, eax
    ret
.Larena_trim_bad:
    mov   rax, -1
    ret

# arena_destroy(rdi = arena): give the whole block back to the kernel
arena_destroy:
    mov   rsi, [rdi + arena.cap]
    mov   rdi, [rdi + arena.base]
    mov   eax, 11                   # munmap
    syscall
    ret
