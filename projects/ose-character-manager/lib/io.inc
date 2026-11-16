# io.inc - shared input/output helpers for the OSE character manager (the TEXTUAL way).
# Included with:  .include "io.inc"   (assemble with  llvm-mc -I ../../projects/ose-character-manager/lib/ ...)
# This pastes the macros and the function code into your program. Chapter 20 shows the other way: assemble
# io.asm separately and LINK it (the same code, in io_functions.inc, is used either way).
.intel_syntax noprefix

.include "macros.inc"
.include "io_functions.inc"
