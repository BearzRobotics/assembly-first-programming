# count.asm: count_above(values, count, limit) -> how many values are greater than limit.  Called from C (main.c).
.intel_syntax noprefix

.globl count_above

.text
count_above:                        # size_t count_above(const int *values, size_t count, int limit)
    push  rbx                       # FIX: rbx belongs to the caller; save it...
    xor   eax, eax                  # how many so far
    xor   ebx, ebx                  # index
.Lcount_above_next:
    cmp   rbx, rsi
    jae   .Lcount_above_done
    cmp   [rdi + rbx*4], edx
    jle   .Lcount_above_skip
    inc   rax
.Lcount_above_skip:
    inc   rbx
    jmp   .Lcount_above_next
.Lcount_above_done:
    pop   rbx                       # ...and give it back unchanged
    ret
