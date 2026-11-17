# bitset.inc - a growable set of small integers, one BIT each (Chapter 20).
# Included with:  .include "bitset.inc"      (it includes heap.inc itself)
.intel_syntax noprefix

.ifndef BITSET_INC
.equ BITSET_INC, 1
.include "heap.inc"
.include "bitset_functions.inc"
.endif
