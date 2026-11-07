# count.asm: count_above(values, count, limit) -> how many values are greater than limit.  Called from C (main.c).
.intel_syntax noprefix

.globl count_above_bad

.text
count_above_bad:                        # size_t count_above(const int *values, size_t count, int limit)
    xor   eax, eax                  # how many so far
    xor   ebx, ebx                  # index
.Lcount_above_bad_next:
    cmp   rbx, rsi
    jae   .Lcount_above_bad_done
    cmp   [rdi + rbx*4], edx
    jle   .Lcount_above_bad_skip
    inc   rax
.Lcount_above_bad_skip:
    inc   rbx
    jmp   .Lcount_above_bad_next
.Lcount_above_bad_done:
    ret
