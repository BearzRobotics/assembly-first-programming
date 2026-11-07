# heap_functions.inc - a tiny memory allocator for the OSE character manager (Chapter 14).
# Include with  .include "heap.inc"  (heap.inc also pulls in the macros it needs).
#
# THE DESIGN (chosen for being short enough to read, not for being fast):
#   every block is its OWN anonymous memory mapping, made with the mmap system call and given back with munmap.
#   The first 16 bytes of the mapping are a HEADER holding the mapping's length; the caller gets the address
#   just after it. So the pointer you receive is 16-byte aligned, and mem_free can find the length by itself.
#   The kernel hands out whole PAGES (4096 bytes), so even a 1-byte request uses a page; the memory the kernel
#   gives out for a fresh anonymous mapping is ZERO-filled.
#
#   [ header: 8 bytes length | 8 bytes unused ][ your bytes ........................... ]
#   ^ mapping start (page aligned)             ^ pointer returned to the caller (mapping + 16)
#
# THE RULES (the "contract" every allocator has):
#   * mem_alloc returns a pointer, or 0 if memory could not be had. ALWAYS check for 0.
#   * The caller OWNS the block until it passes it to mem_free (or mem_resize, which may move it).
#   * Free a block once. Do not touch it afterwards. Do not keep copies of its address across mem_resize.
#
# Linux system calls used (see Appendix D):  mmap = 9, munmap = 11.  Errors come back as -errno in rax,
# which is a number in the range -4095 .. -1; as an UNSIGNED number that is above -4096.

.intel_syntax noprefix

.text

# mem_alloc(rdi = size in bytes) -> rax = pointer to `size` zeroed bytes, or 0 if out of memory
mem_alloc:
    mov   rax, 1 << 46              # refuse absurd sizes now, so the arithmetic below cannot overflow
    cmp   rdi, rax
    ja    .Lmem_alloc_fail
    lea   rsi, [rdi + 16 + 4095]    # header + request, rounded UP to a whole number of pages
    and   rsi, -4096
    push  rsi                       # the syscall does not change rsi, but keep it explicit
    xor   edi, edi                  # addr = 0: let the kernel choose
    mov   edx, 3                    # prot = PROT_READ | PROT_WRITE
    mov   r10d, 0x22                # flags = MAP_PRIVATE | MAP_ANONYMOUS
    mov   r8, -1                    # fd = -1 (no file)
    xor   r9d, r9d                  # offset = 0
    mov   eax, 9                    # mmap
    syscall
    pop   rsi
    cmp   rax, -4095
    ja    .Lmem_alloc_fail          # -4095 .. -1 as unsigned: an error
    mov   [rax], rsi                # header: the length of the mapping
    add   rax, 16
    ret
.Lmem_alloc_fail:
    xor   eax, eax
    ret

# mem_free(rdi = pointer from mem_alloc, or 0): give the block back to the system. Freeing 0 does nothing.
mem_free:
    test  rdi, rdi
    jz    .Lmem_free_done
    sub   rdi, 16                   # back to the start of the mapping
    mov   rsi, [rdi]                # its length, from the header
    mov   eax, 11                   # munmap
    syscall
.Lmem_free_done:
    ret

# mem_usable(rdi = pointer from mem_alloc) -> rax = how many bytes the caller may use (at least the size asked for)
mem_usable:
    mov   rax, [rdi - 16]
    sub   rax, 16
    ret

# mem_resize(rdi = old pointer or 0, rsi = new size) -> rax = pointer to a block of the new size, or 0 on failure
# The new block starts with the old contents (as many bytes as fit); the rest is zero. The old block is freed.
# The block MAY MOVE, so every other copy of the old address is dead after a successful call.
# On failure (rax = 0) the old block is untouched and still yours.
mem_resize:
    push  rbx
    push  r12
    push  r13
    mov   rbx, rdi                  # old block
    mov   r12, rsi                  # new size
    mov   rdi, rsi
    call  mem_alloc
    test  rax, rax
    jz    .Lmem_resize_out          # failed: old block untouched
    test  rbx, rbx
    jz    .Lmem_resize_out          # there was no old block: nothing to copy
    mov   r13, rax                  # the new block
    mov   rdi, rbx
    call  mem_usable
    mov   rcx, rax                  # old usable size
    cmp   rcx, r12
    jbe   .Lmem_resize_copy
    mov   rcx, r12                  # shrinking: copy only what fits
.Lmem_resize_copy:
    mov   rdi, r13
    mov   rsi, rbx
    cld
    rep movsb
    mov   rdi, rbx
    call  mem_free
    mov   rax, r13
.Lmem_resize_out:
    pop   r13
    pop   r12
    pop   rbx
    ret
