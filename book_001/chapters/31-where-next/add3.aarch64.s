.globl add3
add3:                       // a in w0, b in w1, c in w2; result in w0
    add   w0, w0, w1
    add   w0, w0, w2
    ret
