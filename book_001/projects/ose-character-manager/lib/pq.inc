# pq.inc - a priority queue: a binary min-heap of (priority, payload) pairs (Chapter 18).
# Included with:  .include "pq.inc"      (it includes vec.inc, and so heap.inc, itself)
.intel_syntax noprefix

.ifndef PQ_INC
.equ PQ_INC, 1
.include "vec.inc"
.include "pq_functions.inc"
.endif
