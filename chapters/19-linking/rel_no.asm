; rel_no.asm - the SAME instruction, assembled WITHOUT "default rel": the data is reached by absolute address.
; NASM 3 warns about this ("implicit DEFAULT ABS is deprecated"): that is why every file in this book starts
; with "default rel". Compare with rel_yes.asm:  make rel
global f
section .data
x: dd 5
section .text
f:  mov   eax, [x]
    ret
