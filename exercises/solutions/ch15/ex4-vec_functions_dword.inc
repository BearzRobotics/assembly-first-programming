# Exercise 4: vec_functions.inc with ONE change, in vec_insert: the backward copy moves 4 bytes at a time (rep movsd)
# instead of 1 byte at a time (rep movsb). This is only correct if the element size is a multiple of 4
# (true for the 4-byte numbers and the 52-byte characters used in this book). To try it: put this file in a
# directory by itself as vec_functions.inc, together with copies of the other lib files, and build with -I there.
# Original header follows.
# vec_functions.inc - a growable array of fixed-size elements (Chapter 15).
#
# A vec is a small record (24 bytes) that DESCRIBES an array living on the heap:
#
#     vec.data  8 bytes   address of the element storage (0 while the vec is empty)
#     vec.len   4 bytes   how many elements are stored
#     vec.cap   4 bytes   how many fit before the storage must grow
#     vec.elem  4 bytes   the size of one element in bytes (fixed when the vec is created)
#
# Elements are COPIED in and out, so a vec can hold numbers, bytes, or whole records (a character is 52 bytes).
# The storage doubles when full (starting at 4 elements), so a push costs O(1) on average (Chapter 14).
#
# THE RULES:
#   * Every function takes a pointer to the vec in rdi.
#   * Pointers returned by vec_get / vec_push / vec_insert point INTO the storage. They are valid only until the
#     next call that can grow the vec (vec_push, vec_insert) or remove from it. Keep an INDEX, not the pointer.
#   * Out of memory is reported (0 / eax = 0); the vec is then unchanged and still valid.
#   * vec_free gives the storage back; the vec is empty and may be reused.
# Everything follows the System V AMD64 calling convention; results in rax / eax.

# layout of vec: each field is a constant holding its byte offset
.intel_syntax noprefix

.equ vec.data, 0
.equ vec.len, vec.data + 8
.equ vec.cap, vec.len + 4
.equ vec.elem, vec.cap + 4
           # size rounded up to a multiple of 8
.equ vec_size, ((vec.elem + 4) + 7) & ~7

.text

# vec_init(rdi = vec*, esi = element size in bytes)
vec_init:
    mov   qword ptr [rdi + vec.data], 0
    mov   dword ptr [rdi + vec.len], 0
    mov   dword ptr [rdi + vec.cap], 0
    mov   [rdi + vec.elem], esi
    ret

# vec_free(rdi = vec*): give the storage back and make the vec empty
vec_free:
    push  rbx
    mov   rbx, rdi
    mov   rdi, [rbx + vec.data]
    call  mem_free
    mov   qword ptr [rbx + vec.data], 0
    mov   dword ptr [rbx + vec.len], 0
    mov   dword ptr [rbx + vec.cap], 0
    pop   rbx
    ret

# vec_reserve(rdi = vec*) -> eax = 1 if there is room for one more element (growing the storage if needed), else 0
# (internal helper of vec_push and vec_insert)
vec_reserve:
    push  rbx
    push  r12
    mov   rbx, rdi
    mov   eax, [rbx + vec.len]
    cmp   eax, [rbx + vec.cap]
    jb    .Lvec_reserve_yes         # len < cap: there is room
    mov   r12d, [rbx + vec.cap]
    add   r12d, r12d                # double ...
    cmp   r12d, 4
    jae   .Lvec_reserve_size
    mov   r12d, 4                   # ... but start with room for 4
.Lvec_reserve_size:
    mov   edx, [rbx + vec.elem]
    mov   rsi, r12
    imul  rsi, rdx                  # bytes = new capacity * element size
    mov   rdi, [rbx + vec.data]
    call  mem_resize
    test  rax, rax
    jz    .Lvec_reserve_no          # out of memory: the vec is unchanged
    mov   [rbx + vec.data], rax     # the storage may have MOVED
    mov   [rbx + vec.cap], r12d
.Lvec_reserve_yes:
    mov   eax, 1
    jmp   .Lvec_reserve_out
.Lvec_reserve_no:
    xor   eax, eax
.Lvec_reserve_out:
    pop   r12
    pop   rbx
    ret

# vec_push(rdi = vec*, rsi = address of the element to copy in) -> rax = address of the stored copy, or 0
vec_push:
    push  rbx
    push  r12
    mov   rbx, rdi
    mov   r12, rsi
    call  vec_reserve
    test  eax, eax
    jz    .Lvec_push_fail
    mov   eax, [rbx + vec.len]
    mov   ecx, [rbx + vec.elem]
    imul  rax, rcx
    add   rax, [rbx + vec.data]     # the first free slot: data + len * elem
    mov   rdi, rax
    mov   rdx, rax                  # remember it (rep movsb moves rdi)
    mov   rsi, r12
    cld
    rep movsb                       # rcx = elem bytes
    inc   dword ptr [rbx + vec.len]
    mov   rax, rdx
    jmp   .Lvec_push_out
.Lvec_push_fail:
    xor   eax, eax
.Lvec_push_out:
    pop   r12
    pop   rbx
    ret

# vec_get(rdi = vec*, esi = index) -> rax = address of that element, or 0 if the index is out of range
vec_get:
    cmp   esi, [rdi + vec.len]
    jae   .Lvec_get_none
    mov   eax, esi
    mov   ecx, [rdi + vec.elem]
    imul  rax, rcx
    add   rax, [rdi + vec.data]
    ret
.Lvec_get_none:
    xor   eax, eax
    ret

# vec_pop(rdi = vec*, rsi = where to copy the last element, or 0 to discard it) -> eax = 1, or 0 if the vec was empty
vec_pop:
    mov   eax, [rdi + vec.len]
    test  eax, eax
    jz    .Lvec_pop_empty
    dec   eax
    mov   [rdi + vec.len], eax      # the vec is one shorter; eax = the index of the element that was last
    test  rsi, rsi
    jz    .Lvec_pop_done
    mov   ecx, [rdi + vec.elem]
    imul  rax, rcx
    add   rax, [rdi + vec.data]     # address of the old last element (its bytes are still there)
    mov   rdi, rsi                  # destination
    mov   rsi, rax                  # source
    cld
    rep movsb
.Lvec_pop_done:
    mov   eax, 1
    ret
.Lvec_pop_empty:
    xor   eax, eax
    ret

# vec_remove(rdi = vec*, esi = index) -> eax = 1, or 0 if the index is out of range
# Slides every later element down one place (a FORWARD copy: the destination is below the source).
vec_remove:
    mov   eax, [rdi + vec.len]
    cmp   esi, eax
    jae   .Lvec_remove_bad
    sub   eax, esi
    dec   eax                       # how many elements come after the removed one
    mov   ecx, [rdi + vec.elem]
    imul  rax, rcx
    mov   r8, rax                   # bytes to move
    mov   eax, esi
    imul  rax, rcx
    add   rax, [rdi + vec.data]     # address of the removed element
    dec   dword ptr [rdi + vec.len]
    mov   rdi, rax                  # destination: the removed element's place
    lea   rsi, [rax + rcx]          # source: the element after it
    mov   rcx, r8
    cld
    rep movsb
    mov   eax, 1
    ret
.Lvec_remove_bad:
    xor   eax, eax
    ret

# vec_insert(rdi = vec*, esi = index, rdx = address of the element to copy in) -> rax = address of the stored copy, or 0
# index may equal len (that appends). Slides the later elements UP one place first: a BACKWARD copy, last byte
# first, because the destination is above the source and the two ranges overlap (a forward copy would smear the
# first element over all the others).
vec_insert:
    push  rbx
    push  r12
    push  r13
    mov   rbx, rdi
    mov   r12d, esi
    mov   r13, rdx
    cmp   r12d, [rbx + vec.len]
    ja    .Lvec_insert_fail         # index beyond the end
    call  vec_reserve               # (rdi is still the vec)
    test  eax, eax
    jz    .Lvec_insert_fail
    mov   ecx, [rbx + vec.elem]
    mov   eax, [rbx + vec.len]
    sub   eax, r12d
    imul  rax, rcx
    mov   r8, rax                   # bytes to move up
    mov   eax, [rbx + vec.len]
    imul  rax, rcx
    add   rax, [rbx + vec.data]     # one past the last used byte
    test  r8, r8
    jz    .Lvec_insert_moved        # inserting at the end: nothing to slide
    lea   rsi, [rax - 4]            # the last dword of the range being moved
    lea   rdi, [rax + rcx - 4]
    mov   rcx, r8
    shr   rcx, 2
    std
    rep movsd
    cld
.Lvec_insert_moved:
    mov   ecx, [rbx + vec.elem]
    mov   eax, r12d
    imul  rax, rcx
    add   rax, [rbx + vec.data]     # the slot for the new element
    mov   rdi, rax
    mov   rdx, rax
    mov   rsi, r13
    cld
    rep movsb
    inc   dword ptr [rbx + vec.len]
    mov   rax, rdx
    jmp   .Lvec_insert_out
.Lvec_insert_fail:
    xor   eax, eax
.Lvec_insert_out:
    pop   r13
    pop   r12
    pop   rbx
    ret
