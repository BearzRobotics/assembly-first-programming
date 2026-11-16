# columns.inc - the column helpers of the fully data-oriented version (the challenge solution of Chapter 22).
# Included after lib/party.inc. No function here, or anywhere in example-dod, takes or builds a 52-byte character record:
# a character is an INDEX, and a "party" (seven vecs, lib/party.inc) is the only shape of storage for characters. The party,
# the graveyard (the undo stack) and the file being loaded are all parties; the starting characters and the default
# new character are parties too, whose vecs point at constant tables in .data.
#
#   elem_ptr(rdi = party*, esi = column offset (party.xp ... party.scores), edx = index) -> rax = address of that element
#   cols_append_from(rdi = dst*, rsi = src*, edx = src index) -> eax = 1, or 0 if memory ran out (dst is then unchanged)
#   cols_insert_from(rdi = dst*, esi = dst index, rdx = src*, ecx = src index) -> eax = 1, or 0 (dst unchanged)
#   cols_pop(rdi = party*): remove the last character from every column
# System V AMD64 convention.
.intel_syntax noprefix

.text

elem_ptr:
    mov   eax, esi
    lea   rdi, [rdi + rax]          # the column's vec
    mov   esi, edx
    jmp   vec_get                   # the element's address (or 0 if the index is out of range)

# cols_append_from: element `idx` of every src column is pushed onto the end of the matching dst column
cols_append_from:
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    mov   r14, rdi                  # dst
    mov   r15, rsi                  # src
    mov   ebx, edx                  # src index
    xor   r12d, r12d                # r12 = byte offset of the column's vec inside a party
.Lcols_append_from_next:
    lea   rdi, [r15 + r12]
    mov   esi, ebx
    call  vec_get
    lea   rdi, [r14 + r12]
    mov   rsi, rax
    call  vec_push
    test  rax, rax
    jz    .Lcols_append_from_failed
    add   r12d, vec_size
    cmp   r12d, offset party_size
    jb    .Lcols_append_from_next
    mov   eax, 1
    jmp   .Lcols_append_from_out
.Lcols_append_from_failed:          # the columns before this one got the element: take it off again
    test  r12d, r12d
    jz    .Lcols_append_from_none
    sub   r12d, vec_size
    lea   rdi, [r14 + r12]
    xor   esi, esi
    call  vec_pop
    jmp   .Lcols_append_from_failed
.Lcols_append_from_none:
    xor   eax, eax
.Lcols_append_from_out:
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret

# cols_insert_from: element `sidx` of every src column is inserted at `didx` of the matching dst column
cols_insert_from:
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    push  rbp
    sub   rsp, 8
    mov   r14, rdi                  # dst
    mov   ebp, esi                  # dst index
    mov   r15, rdx                  # src
    mov   ebx, ecx                  # src index
    xor   r12d, r12d
.Lcols_insert_from_next:
    lea   rdi, [r15 + r12]
    mov   esi, ebx
    call  vec_get
    lea   rdi, [r14 + r12]
    mov   esi, ebp
    mov   rdx, rax
    call  vec_insert
    test  rax, rax
    jz    .Lcols_insert_from_failed
    add   r12d, vec_size
    cmp   r12d, offset party_size
    jb    .Lcols_insert_from_next
    mov   eax, 1
    jmp   .Lcols_insert_from_out
.Lcols_insert_from_failed:
    test  r12d, r12d
    jz    .Lcols_insert_from_none
    sub   r12d, vec_size
    lea   rdi, [r14 + r12]
    mov   esi, ebp
    call  vec_remove
    jmp   .Lcols_insert_from_failed
.Lcols_insert_from_none:
    xor   eax, eax
.Lcols_insert_from_out:
    add   rsp, 8
    pop   rbp
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret

# cols_pop: take the last character off every column (the graveyard's "pop")
cols_pop:
    push  rbx
    push  r12
    push  r13
    mov   rbx, rdi
    xor   r12d, r12d
.Lcols_pop_next:
    lea   rdi, [rbx + r12]
    xor   esi, esi
    call  vec_pop
    add   r12d, vec_size
    cmp   r12d, offset party_size
    jb    .Lcols_pop_next
    pop   r13
    pop   r12
    pop   rbx
    ret
