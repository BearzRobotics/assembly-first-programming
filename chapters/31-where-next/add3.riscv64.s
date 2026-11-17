.globl add3
add3:                       # a in a0, b in a1, c in a2; result in a0
    addw  a0, a0, a1
    addw  a0, a0, a2
    ret
