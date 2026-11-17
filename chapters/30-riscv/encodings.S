# encodings.S - one instruction of each format, to look at their bits (make encodings). It is not meant to run.
        .text
r_type:  add   a0, a1, a2          # R: register, register, register
i_type:  addi  a0, a1, -5          # I: register, 12-bit immediate (also loads, jalr)
s_type:  sd    a0, 16(sp)          # S: a store: the offset is split in two places
b_type:  beq   a0, a1, r_type      # B: a conditional branch, offset in units of 2 bytes
u_type:  lui   a0, 0x12345         # U: a 20-bit immediate for the upper bits
j_type:  jal   ra, r_type          # J: a jump with a 20-bit offset
