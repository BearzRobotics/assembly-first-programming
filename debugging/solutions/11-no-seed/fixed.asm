# fixed.asm - the generator is seeded before the first roll.
# Build: make    Run: ./fixed   (a different roll each run)
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "random.inc"

.data
defstr msg, "You rolled "
defstr nl, "\n"

.text
_start:
    call  rng_seed_system           # fill the generator's state from the kernel
    mov   edi, 3
    mov   esi, 6
    call  roll_dice
    mov   r12d, eax
    say   msg
    mov   edi, r12d
    call  write_num
    say   nl
    mov   eax, 60
    xor   edi, edi
    syscall
