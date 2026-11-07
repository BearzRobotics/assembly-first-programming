# real16.inc - call and return for 16-bit real mode, written in Intel syntax.
#
# THE PROBLEM: after `.code16`, llvm-mc still assembles Intel-syntax `call label` and `ret` with the 32-bit operand size:
#     call label  ->  66 E8 <4 bytes>   (pushes a 4-byte return address)      ret  ->  66 C3
# They pair up with each other, so a program using only them works, but it wastes bytes and changes what is on the stack,
# which matters as soon as you push a return address yourself or return with a far return. The 16-bit forms are
#     call label  ->  E8 <2 bytes>       ret  ->  C3
# llvm-mc produces them for the AT&T spellings `callw` and `retw`, so these macros switch syntax for one instruction.
.intel_syntax noprefix

.macro call16 target
    .att_syntax prefix
    callw \target
    .intel_syntax noprefix
.endm

.macro ret16
    .att_syntax prefix
    retw
    .intel_syntax noprefix
.endm
