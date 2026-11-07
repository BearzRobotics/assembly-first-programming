# file.inc - file input/output helpers (open, write_all, read_all, file_load, file_save) for the OSE character manager.
# Included with:  .include "file.inc"      (it includes heap.inc itself; it needs io.inc for strlen)
.intel_syntax noprefix

.ifndef FILE_INC
.equ FILE_INC, 1
.include "heap.inc"
.include "file_functions.inc"
.endif
