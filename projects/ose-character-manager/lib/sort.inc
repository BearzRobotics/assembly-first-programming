# sort.inc - sorting and searching (Chapter 20): insertion sort, quicksort, a stable merge sort of INDEXES with a
# comparison callback, counting sort, and binary-search bounds.
# Included with:  .include "sort.inc"
# It needs nothing else (the caller provides the scratch memory a merge sort uses). cmp_name wants NAME_ENTRY, the size
# of one entry of the name column (party.inc defines it); include party.inc first, or the default of 33 is used.
.intel_syntax noprefix

.ifndef SORT_INC
.equ SORT_INC, 1
.include "sort_functions.inc"
.endif
