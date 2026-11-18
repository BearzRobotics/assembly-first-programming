@ add3 for 32-bit ARM (the A32 instruction set): a in r0, b in r1, c in r2; result in r0
.globl add3
add3:
    add   r0, r0, r1
    add   r0, r0, r2
    bx    lr
