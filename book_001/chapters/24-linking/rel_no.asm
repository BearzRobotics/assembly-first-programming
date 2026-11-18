# rel_no.asm - the SAME instruction, written as [x]: the data is reached by an absolute address.
# Programs in this book use [rip + x] for variables (position-independent, like compiler output).
# Compare with rel_yes.asm:  make rel
.intel_syntax noprefix

.globl f
.data
x:      .long 5
.text
f:      mov   eax, [x]
        ret
