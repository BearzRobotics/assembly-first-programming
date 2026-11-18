# pool_functions.inc - the code of the pool allocator (Chapter 19). Include it with  .include "pool.inc".
#
# THE IDEA: every object has the same size, so a slot is a slot. Free slots are chained into a FREE LIST that lives
# INSIDE the free slots themselves (the first four bytes of a free slot hold the index of the next free slot), so
# the pool needs no header per object and no search: alloc takes the head of the list, free puts a slot back at the head.
#
#   pool.free = 3
#   slot:    0       1       2       3       4       5
#          +-----+ +-----+ +-----+ +-----+ +-----+ +-----+
#          |  A  | |  B  | |  C  | |  4  | |  5  | |NONE |      slots 3, 4, 5 are free; 3 holds "next is 4"
#          +-----+ +-----+ +-----+ +-----+ +-----+ +-----+
#   gens:  [  1  ] [  1  ] [  3  ] [  2  ] [  0  ] [  0  ]
#
# THE GENERATION ARRAY makes the handles safe. A slot's generation is ODD while it is in use and EVEN while it is
# free: alloc adds 1, free adds 1. A handle remembers the generation its slot had when it was made, so a handle
# to a slot that has since been freed (and perhaps reused) no longer matches and is REJECTED, instead of silently
# reading somebody else's object. (After 2^31 allocate/free cycles of one single slot the generation wraps around
# and an ancient handle could match again; a real library retires such a slot. This one does not.)
#
# The pool GROWS when it is full: new arrays twice as big, the old contents copied over, the old arrays unmapped. Slot
# ADDRESSES change when that happens; handles do not. That is why you keep handles, not pointers (Chapter 14's
# stale pointer, Chapter 16's "an index, not a pointer").
#
# Conventions: System V AMD64. A freshly allocated slot is ZEROED. The pointers pool_alloc and pool_get return are
# good until the next pool_alloc (it may grow the pool) or until the slot is freed.

.intel_syntax noprefix

.text

# pool_map(rdi = bytes) -> rax = address of a new zero-filled mapping of at least that many bytes, or 0
pool_map:
    add   rdi, 4095
    and   rdi, -4096
    mov   rsi, rdi
    xor   edi, edi
    mov   edx, 3                    # PROT_READ | PROT_WRITE
    mov   r10d, 0x22                # MAP_PRIVATE | MAP_ANONYMOUS
    mov   r8, -1
    xor   r9d, r9d
    mov   eax, 9                    # mmap
    syscall
    cmp   rax, -4095
    ja    .Lpool_map_fail
    ret
.Lpool_map_fail:
    xor   eax, eax
    ret

# pool_grow(rdi = pool, esi = new capacity, bigger than the old one) -> rax = 0, or -1 if memory ran out
# Makes new arrays, copies the old ones in, chains the new slots into the free list, unmaps the old arrays.
pool_grow:
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    mov   rbx, rdi
    mov   r12d, esi                 # the new capacity
    mov   r15d, [rbx + pool.cap]    # the old capacity
    cmp   r12d, r15d
    jbe   .Lpool_grow_fail
    mov   r8d, [rbx + pool.elem]
    mov   edi, r12d
    imul  rdi, r8                   # bytes of the new slot array
    call  pool_map
    test  rax, rax
    jz    .Lpool_grow_fail
    mov   r13, rax
    mov   edi, r12d
    shl   rdi, 2                    # bytes of the new generation array (zero-filled: every slot starts even = free)
    call  pool_map
    test  rax, rax
    jz    .Lpool_grow_undo
    mov   r14, rax
    mov   r8d, [rbx + pool.elem]
    mov   ecx, r15d
    imul  rcx, r8                   # copy the old slots ...
    mov   rsi, [rbx + pool.slots]
    mov   rdi, r13
    rep   movsb
    mov   ecx, r15d
    shl   rcx, 2                    # ... and the old generations
    mov   rsi, [rbx + pool.gens]
    mov   rdi, r14
    rep   movsb
    mov   ecx, r15d                 # chain the NEW slots r15 .. r12-1: each one's link is the next index,
.Lpool_grow_link:                   # and the last one's link is the old head of the free list
    lea   edx, [rcx + 1]
    cmp   edx, r12d
    jb    .Lpool_grow_next
    mov   edx, [rbx + pool.free]
.Lpool_grow_next:
    mov   r9, rcx
    imul  r9, r8
    mov   [r13 + r9], edx
    inc   ecx
    cmp   ecx, r12d
    jb    .Lpool_grow_link
    mov   rdi, [rbx + pool.slots]   # unmap the old arrays (if there were any)
    test  rdi, rdi
    jz    .Lpool_grow_store
    mov   esi, r15d
    imul  rsi, r8
    mov   eax, 11                   # munmap
    syscall
    mov   rdi, [rbx + pool.gens]
    mov   esi, r15d
    shl   rsi, 2
    mov   eax, 11
    syscall
.Lpool_grow_store:
    mov   [rbx + pool.slots], r13
    mov   [rbx + pool.gens], r14
    mov   [rbx + pool.cap], r12d
    mov   [rbx + pool.free], r15d   # the first new slot is the new head
    add   dword ptr [rbx + pool.maps], 2
    xor   eax, eax
    jmp   .Lpool_grow_out
.Lpool_grow_undo:
    mov   rdi, r13                  # the second mapping failed: give back the first
    mov   esi, r12d
    mov   r8d, [rbx + pool.elem]
    imul  rsi, r8
    mov   eax, 11
    syscall
.Lpool_grow_fail:
    mov   rax, -1
.Lpool_grow_out:
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret

# pool_init(rdi = pool, esi = bytes per slot, edx = starting number of slots (0 means 4)) -> rax = 0, or -1
# A slot must hold the free list's 4-byte link, so esi must be at least 4 (and at most 65536). It is rounded up to a
# multiple of 8.
pool_init:
    push  rbx
    mov   rbx, rdi
    cmp   esi, 4
    jb    .Lpool_init_fail
    cmp   esi, 65536
    ja    .Lpool_init_fail
    add   esi, 7
    and   esi, -8
    mov   [rbx + pool.elem], esi
    xor   eax, eax
    mov   [rbx + pool.slots], rax
    mov   [rbx + pool.gens], rax
    mov   [rbx + pool.cap], eax
    mov   [rbx + pool.live], eax
    mov   [rbx + pool.maps], eax
    mov   dword ptr [rbx + pool.free], POOL_NONE
    test  edx, edx
    jnz   .Lpool_init_size
    mov   edx, 4
.Lpool_init_size:
    cmp   edx, POOL_MAX
    ja    .Lpool_init_fail
    mov   rdi, rbx
    mov   esi, edx
    call  pool_grow
    pop   rbx
    ret
.Lpool_init_fail:
    mov   rax, -1
    pop   rbx
    ret

# pool_alloc(rdi = pool) -> rax = a HANDLE to a new zeroed slot, rdx = the slot's address; rax = 0 if memory ran out
pool_alloc:
    push  rbx
    mov   rbx, rdi
    mov   eax, [rbx + pool.free]
    cmp   eax, POOL_NONE
    jne   .Lpool_alloc_take
    mov   esi, [rbx + pool.cap]     # no free slot: double the pool
    add   esi, esi
    cmp   esi, 4
    jae   .Lpool_alloc_size
    mov   esi, 4
.Lpool_alloc_size:
    cmp   esi, POOL_MAX
    ja    .Lpool_alloc_fail
    mov   rdi, rbx
    call  pool_grow
    test  rax, rax
    jnz   .Lpool_alloc_fail
    mov   eax, [rbx + pool.free]
.Lpool_alloc_take:
    mov   r9d, eax                  # the index of the slot we take
    mov   ecx, [rbx + pool.elem]
    mov   r8, r9
    imul  r8, rcx
    add   r8, [rbx + pool.slots]    # the slot's address
    mov   edx, [r8]                 # its link: the next free slot
    mov   [rbx + pool.free], edx    # becomes the head
    mov   rdi, r8
    xor   eax, eax
    rep   stosb                     # zero the slot (this also removes the link from the object's bytes)
    mov   r10, [rbx + pool.gens]
    add   dword ptr [r10 + r9*4], 1 # even -> odd: the slot is in use
    mov   eax, [r10 + r9*4]
    shl   rax, 32
    or    rax, r9                   # handle = generation << 32 | index
    inc   dword ptr [rbx + pool.live]
    mov   rdx, r8
    pop   rbx
    ret
.Lpool_alloc_fail:
    xor   eax, eax
    xor   edx, edx
    pop   rbx
    ret

# pool_get(rdi = pool, rsi = handle) -> rax = the slot's address, or 0 if the handle is stale or was never valid
pool_get:
    mov   eax, esi                  # the index
    shr   rsi, 32                   # the generation
    cmp   eax, [rdi + pool.cap]
    jae   .Lpool_get_fail
    test  sil, 1
    jz    .Lpool_get_fail           # an even generation was never handed out in a handle (0 is the null handle)
    mov   rcx, [rdi + pool.gens]
    cmp   [rcx + rax*4], esi
    jne   .Lpool_get_fail           # the slot has been freed (and maybe reused) since this handle was made
    mov   ecx, [rdi + pool.elem]
    imul  rax, rcx
    add   rax, [rdi + pool.slots]
    ret
.Lpool_get_fail:
    xor   eax, eax
    ret

# pool_free(rdi = pool, rsi = handle) -> eax = 1 if the slot was freed, 0 if the handle was stale (a double free is caught)
pool_free:
    mov   eax, esi
    shr   rsi, 32
    cmp   eax, [rdi + pool.cap]
    jae   .Lpool_free_fail
    test  sil, 1
    jz    .Lpool_free_fail
    mov   rcx, [rdi + pool.gens]
    cmp   [rcx + rax*4], esi
    jne   .Lpool_free_fail
    add   dword ptr [rcx + rax*4], 1 # odd -> even: every handle to this slot is now stale
    mov   esi, [rdi + pool.free]
    mov   r8d, [rdi + pool.elem]
    imul  r8, rax
    add   r8, [rdi + pool.slots]
    mov   [r8], esi                 # the slot's link: the old head ...
    mov   [rdi + pool.free], eax    # ... and the slot becomes the head
    dec   dword ptr [rdi + pool.live]
    mov   eax, 1
    ret
.Lpool_free_fail:
    xor   eax, eax
    ret

# pool_destroy(rdi = pool): give both arrays back to the kernel
pool_destroy:
    push  rbx
    mov   rbx, rdi
    mov   rdi, [rbx + pool.slots]
    test  rdi, rdi
    jz    .Lpool_destroy_done
    mov   esi, [rbx + pool.cap]
    mov   ecx, [rbx + pool.elem]
    imul  rsi, rcx
    mov   eax, 11
    syscall
    mov   rdi, [rbx + pool.gens]
    mov   esi, [rbx + pool.cap]
    shl   rsi, 2
    mov   eax, 11
    syscall
.Lpool_destroy_done:
    xor   eax, eax
    mov   [rbx + pool.slots], rax
    mov   [rbx + pool.gens], rax
    mov   [rbx + pool.cap], eax
    mov   [rbx + pool.live], eax
    pop   rbx
    ret
