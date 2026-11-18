.globl add3
add3:                       ; 16-bit ints here: a in r25:r24, b in r23:r22, c in r21:r20; result in r25:r24
    add   r24, r22
    adc   r25, r23
    add   r24, r20
    adc   r25, r21
    ret
