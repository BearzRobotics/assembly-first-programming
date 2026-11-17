# ex3: add3 for RV32 (32-bit RISC-V). There is no addw: the plain add is already 32 bits wide. Same size, different opcode.
.globl add3
add3:
 add a0, a0, a1
 add a0, a0, a2
 ret
