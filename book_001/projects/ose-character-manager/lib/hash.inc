# hash.inc - hash functions and the hash index (hmap), built on the allocator (Chapter 17).
# Included with:  .include "hash.inc"      (it includes heap.inc itself)
.intel_syntax noprefix

.ifndef HASH_INC
.equ HASH_INC, 1
.include "heap.inc"
.include "hash_functions.inc"
.endif
