# tree.inc - a binary search tree whose nodes live in an array and whose links are INDICES (Chapter 18).
# Included with:  .include "tree.inc"      (it includes vec.inc, and so heap.inc, itself)
.intel_syntax noprefix

.ifndef TREE_INC
.equ TREE_INC, 1
.include "vec.inc"
.include "tree_functions.inc"
.endif
