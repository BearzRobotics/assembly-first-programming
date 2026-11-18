# Exercise 4: "4d6, drop the lowest" (a popular variant, not a claim about the OSE rules).
# roll_4d6_drop(): roll four d6, add them up, subtract the smallest.  Six scores, seed 5.
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "random.inc"
.data
defstr gap, " "
defstr nl, "\n"
.text

# roll_4d6_drop() -> eax = sum of the four dice minus the lowest
roll_4d6_drop:
    push  rbx
    push  r12
    push  r13
    xor   ebx, ebx                   # sum
    mov   r12d, 7                    # lowest so far (any d6 is lower than 7)
    mov   r13d, 4                    # dice left
.Lroll_4d6_drop_die:
    mov   edi, 6
    call  rng_uniform
    inc   eax                        # 1..6
    add   ebx, eax
    cmp   eax, r12d
    jae   .Lroll_4d6_drop_not_lower
    mov   r12d, eax
.Lroll_4d6_drop_not_lower:
    dec   r13d
    jnz   .Lroll_4d6_drop_die
    sub   ebx, r12d                  # drop the lowest
    mov   eax, ebx
    pop   r13
    pop   r12
    pop   rbx
    ret

_start:
    mov   edi, 5
    call  rng_seed
    xor   r12d, r12d
.L_start_next:
    call  roll_4d6_drop
    mov   edi, eax
    call  write_num
    say   gap
    inc   r12d
    cmp   r12d, 6
    jb    .L_start_next
    say   nl
    mov   eax, 60
    xor   edi, edi
    syscall
