# arena.inc - a bump ("arena") allocator: one block of memory and a cursor that only moves forward (Chapter 19).
# Included with:  .include "arena.inc"       Standalone: it makes its own mmap, it does not need heap.inc.
#
# An ARENA is 32 bytes (fill it in with arena_init):
#   arena.base   (8)  address of the memory block, page aligned
#   arena.cap    (8)  size of the block in bytes (a whole number of pages)
#   arena.used   (8)  the CURSOR: how many bytes have been handed out, counting alignment padding
#   arena.peak   (8)  the largest `used` has ever been (a high-water mark; arena_reset does not clear it)
.intel_syntax noprefix

.ifndef ARENA_INC
.equ ARENA_INC, 1
.equ arena.base, 0
.equ arena.cap, 8
.equ arena.used, 16
.equ arena.peak, 24
.equ arena_size, 32
.include "arena_functions.inc"
.endif
