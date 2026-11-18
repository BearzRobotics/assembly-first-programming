# add3 for 32-bit MIPS (big endian): a in $a0, b in $a1, c in $a2; result in $v0. The instruction after a jump (the delay slot) runs before it.
.set noreorder
.globl add3
add3:
    addu  $v0, $a0, $a1
    jr    $ra
    addu  $v0, $v0, $a2     # the delay slot: executed before the jump takes effect
