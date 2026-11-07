# heap.inc - the tiny allocator (mem_alloc, mem_free, mem_resize, mem_usable) for the OSE character manager.
# Included with:  .include "heap.inc"
# The %ifndef / %define / %endif lines are an INCLUDE GUARD: if a file is included twice (directly, or because
# vec.inc includes it too), the second time the assembler skips everything, instead of defining each label twice.
.intel_syntax noprefix

.ifndef HEAP_INC
.equ HEAP_INC, 1
.include "heap_functions.inc"
.endif
