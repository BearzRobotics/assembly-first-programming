; random.asm - random numbers and dice as a separate OBJECT FILE (Chapter 19).
; Build:  nasm -f elf64 -g -F dwarf -I ../lib/ -o random.o ../lib/random.asm    then link random.o.
default rel

global rng_seed_system
global rng_seed
global rng_next32
global rng_uniform
global roll_dice
; (rng_state, the generator's state, is NOT exported: only this file can touch it.)

%include "random_functions.inc"
