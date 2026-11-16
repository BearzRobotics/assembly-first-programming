# io.asm - the input/output helpers as a separate OBJECT FILE (Chapter 20).
# Build:  llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I ../lib/ -o io.o ../lib/io.asm    then link io.o with your program.
# A program that uses these functions declares them with `extern` (see ch20-linked/character.asm).

.intel_syntax noprefix

.globl write_buf                    # export the names other files may use
.globl strlen
.globl write_z
.globl write_p
.globl write_num
.globl write_num_pad
.globl read_line
.globl parse_uint

.include "io_functions.inc"
