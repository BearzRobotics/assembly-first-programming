# rel_yes.asm - ONE instruction, written with [rip + x]: the data is reached relative to rip.
# Compare with rel_no.asm:  make rel
.intel_syntax noprefix

.globl f
.data
x:      .long 5
.text
f:      mov   eax, [rip + x]
        ret
