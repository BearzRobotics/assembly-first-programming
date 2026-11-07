# random_functions.inc - the code of the random-number and dice functions for the OSE character manager.
# Used two ways: pasted in with .include "random.inc" (Chapters 11-12), or assembled on its own as random.asm
# and linked (Chapter 19).
#
# Design:
#   * The operating system supplies a few truly unpredictable bytes (getrandom, system call 318).
#   * Those seed a fast, simple pseudo-random generator (xorshift64*), which makes the numbers.
#   * rng_seed(n) seeds it from a number you choose instead, so a run can be repeated exactly (tests!).
# The generator is fine for games. It is NOT suitable for passwords, keys, or anything an attacker must not guess.
#
# Convention (System V AMD64, Chapter 9): arguments rdi, rsi, ...; result rax; callee-saved rbx rbp r12-r15.

.intel_syntax noprefix

.bss
        .balign 8
rng_state: .skip 8                  # the generator's 64-bit state; never 0

.text

# rng_seed_system() -> rax = 0 on success, -1 on failure
# Fills the state with 8 bytes from the kernel: getrandom(&rng_state, 8, 0).
# Reads of up to 256 bytes return in full once the kernel's pool is initialized (man 2 getrandom).
rng_seed_system:
    mov   eax, 318                  # getrandom
    lea   rdi, [rip + rng_state]    # lea with [rip + ...], not "offset": position-independent (Chapter 20 found this)
    mov   esi, 8
    xor   edx, edx                  # flags = 0
    syscall
    cmp   rax, 8
    jne   .Lrng_seed_system_fail
    cmp   qword ptr [rip + rng_state], 0
    jne   .Lrng_seed_system_ok
    mov   qword ptr [rip + rng_state], 1 # xorshift must never start at 0 (it would stay 0 forever)
.Lrng_seed_system_ok:
    xor   eax, eax
    ret
.Lrng_seed_system_fail:
    mov   rax, -1
    ret

# rng_seed(rdi = seed): set the state from a number, using the SplitMix64 mixing steps so that
# nearby seeds (1, 2, 3...) give unrelated sequences.
rng_seed:
    mov   rax, 0x9E3779B97F4A7C15
    add   rax, rdi
    mov   rdx, rax
    shr   rdx, 30
    xor   rax, rdx
    mov   rdx, 0xBF58476D1CE4E5B9
    imul  rax, rdx                  # low 64 bits of the product
    mov   rdx, rax
    shr   rdx, 27
    xor   rax, rdx
    mov   rdx, 0x94D049BB133111EB
    imul  rax, rdx
    mov   rdx, rax
    shr   rdx, 31
    xor   rax, rdx
    test  rax, rax
    jnz   .Lrng_seed_store
    mov   eax, 1
.Lrng_seed_store:
    mov   [rip + rng_state], rax
    ret

# rng_next32() -> eax = the next 32-bit pseudo-random number (xorshift64*)
rng_next32:
    mov   rax, [rip + rng_state]
    mov   rdx, rax
    shr   rdx, 12
    xor   rax, rdx
    mov   rdx, rax
    shl   rdx, 25
    xor   rax, rdx
    mov   rdx, rax
    shr   rdx, 27
    xor   rax, rdx
    mov   [rip + rng_state], rax    # the new state
    mov   rdx, 0x2545F4914F6CDD1D
    imul  rax, rdx
    shr   rax, 32                   # the output is the HIGH 32 bits (they are the best mixed)
    ret

# rng_uniform(edi = n) -> eax = a number in 0..n-1, every value equally likely (n = 0 returns 0)
# "x mod n" alone is biased unless n divides 2^32. So reject the first (2^32 mod n) values of the
# range: what is left is an exact multiple of n values, and each result gets the same share.
rng_uniform:
    push  rbx
    push  r12
    sub   rsp, 8                    # alignment for the call below
    mov   ebx, edi                  # n
    test  ebx, ebx
    jz    .Lrng_uniform_zero
    mov   eax, ebx
    neg   eax                       # 2^32 - n  (as an unsigned 32-bit number)
    xor   edx, edx
    div   ebx                       # edx = (2^32 - n) mod n = 2^32 mod n
    mov   r12d, edx                 # r12 = threshold: draws below it are rejected
.Lrng_uniform_again:
    call  rng_next32
    cmp   eax, r12d
    jb    .Lrng_uniform_again       # too low: draw again
    xor   edx, edx
    div   ebx                       # edx = eax mod n
    mov   eax, edx
    jmp   .Lrng_uniform_out
.Lrng_uniform_zero:
    xor   eax, eax
.Lrng_uniform_out:
    add   rsp, 8
    pop   r12
    pop   rbx
    ret

# roll_dice(edi = count, esi = sides) -> eax = the sum of `count` dice with `sides` sides each ("3d6")
roll_dice:
    push  rbx
    push  r12
    push  r13
    mov   ebx, edi                  # dice left to roll
    mov   r12d, esi                 # sides
    xor   r13d, r13d                # total
.Lroll_dice_next:
    test  ebx, ebx
    jz    .Lroll_dice_done
    mov   edi, r12d
    call  rng_uniform               # 0 .. sides-1
    inc   eax                       # 1 .. sides
    add   r13d, eax
    dec   ebx
    jmp   .Lroll_dice_next
.Lroll_dice_done:
    mov   eax, r13d
    pop   r13
    pop   r12
    pop   rbx
    ret
