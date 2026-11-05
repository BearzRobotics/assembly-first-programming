; rel_yes.asm - ONE instruction, assembled WITH "default rel": the data is reached relative to rip.
; Compare with rel_no.asm:  make rel
default rel
global f
section .data
x: dd 5
section .text
f:  mov   eax, [x]
    ret
