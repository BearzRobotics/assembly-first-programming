# vec.inc - a growable array ("vector") of fixed-size elements, built on the allocator (Chapter 15).
# Included with:  .include "vec.inc"      (it includes heap.inc itself)
.intel_syntax noprefix

.ifndef VEC_INC
.equ VEC_INC, 1
.include "heap.inc"
.include "vec_functions.inc"
.endif
