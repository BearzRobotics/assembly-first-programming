; heap.inc - the tiny allocator (mem_alloc, mem_free, mem_resize, mem_usable) for the OSE character manager.
; Included with:  %include "heap.inc"
; The %ifndef / %define / %endif lines are an INCLUDE GUARD: if a file is included twice (directly, or because
; vec.inc includes it too), the second time the assembler skips everything, instead of defining each label twice.
%ifndef HEAP_INC
%define HEAP_INC
%include "heap_functions.inc"
%endif
