# Exercise 3: what does a DOUBLE FREE do? Two experiments (choose with --defsym):
#   -DTWICE_IN_A_ROW : free a block, then free the same block again at once.
#   (default)        : free A, allocate B (the system tends to reuse the address), then free A AGAIN, then use B.
# Predict the result of each before you run it. Both end in a crash, for different reasons.
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "heap.inc"

.data
defstr s_a, "freed the block once; freeing it a second time...\n"
defstr s_b1, "allocated A, freed A, allocated B: does B have A's old address? "
defstr s_yes, "yes\n"
defstr s_no, "no\n"
defstr s_b2, "freeing A a second time, then writing to B...\n"
defstr s_b3, "(never printed)\n"

.text
_start:
.ifdef TWICE_IN_A_ROW
    mov   edi, 100
    call  mem_alloc
    mov   rbx, rax
    mov   rdi, rbx
    call  mem_free
    say   s_a
    mov   rdi, rbx
    call  mem_free                  # mem_free reads the length from the header: in memory that is already gone
    say   s_b3
.else
    mov   edi, 100
    call  mem_alloc
    mov   r12, rax                  # A
    mov   rdi, r12
    call  mem_free
    mov   edi, 100
    call  mem_alloc
    mov   r13, rax                  # B
    say   s_b1
    cmp   r13, r12
    jne   .L_start_different
    say   s_yes
    jmp   .L_start_stale
.L_start_different:
    say   s_no
.L_start_stale:
    say   s_b2
    mov   rdi, r12                  # the stale pointer to A: A's header is now B's header, so this unmaps B
    call  mem_free
    mov   byte ptr [r13], 1         # writing to B faults: B's page is gone
    say   s_b3
.endif
    mov   eax, 60
    xor   edi, edi
    syscall
