# random.asm - random numbers and dice as a separate OBJECT FILE (Chapter 19).
# Build:  llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I ../lib/ -o random.o ../lib/random.asm    then link random.o.

.intel_syntax noprefix

.globl rng_seed_system
.globl rng_seed
.globl rng_next32
.globl rng_uniform
.globl roll_dice
# (rng_state, the generator's state, is NOT exported: only this file can touch it.)

.include "random_functions.inc"
