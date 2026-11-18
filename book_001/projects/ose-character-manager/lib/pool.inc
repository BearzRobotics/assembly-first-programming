# pool.inc - a fixed-size-slot pool with a FREE LIST and GENERATIONAL HANDLES (Chapter 19).
# Included with:  .include "pool.inc"       Standalone: it makes its own mmaps, it does not need heap.inc.
#
# A POOL is 40 bytes (fill it in with pool_init):
#   pool.slots (8)  address of the slot array: `cap` slots of `elem` bytes each
#   pool.gens  (8)  address of the generation array: one 32-bit number per slot
#   pool.cap   (4)  how many slots there are
#   pool.live  (4)  how many slots are in use
#   pool.free  (4)  index of the first FREE slot, or POOL_NONE; each free slot holds the index of the next one
#   pool.elem  (4)  bytes per slot (the size you asked for, rounded up to a multiple of 8)
#   pool.maps  (4)  how many mmap calls the pool has made (a counter, for the chapter's measurements)
#   (4 bytes unused)
# A HANDLE is 64 bits: the slot index in the low 32 bits, the slot's generation in the high 32. 0 is never a handle.
.intel_syntax noprefix

.ifndef POOL_INC
.equ POOL_INC, 1
.equ pool.slots, 0
.equ pool.gens, 8
.equ pool.cap, 16
.equ pool.live, 20
.equ pool.free, 24
.equ pool.elem, 28
.equ pool.maps, 32
.equ pool_size, 40
.equ POOL_NONE, 0xFFFFFFFF          # the "no next slot" value of the free list
.equ POOL_MAX, 1 << 24              # the most slots a pool will have
.include "pool_functions.inc"
.endif
