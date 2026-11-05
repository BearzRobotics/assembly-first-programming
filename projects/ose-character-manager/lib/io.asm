; io.asm - the input/output helpers as a separate OBJECT FILE (Chapter 19).
; Build:  nasm -f elf64 -g -F dwarf -I ../lib/ -o io.o ../lib/io.asm    then link io.o with your program.
; A program that uses these functions declares them with `extern` (see ch19-linked/character.asm).
default rel

global write_buf                    ; export the names other files may use
global strlen
global write_z
global write_p
global write_num
global write_num_pad
global read_line
global parse_uint

%include "io_functions.inc"
