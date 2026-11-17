# Exercise 2: what does `.bss` need from the startup code?

`fw-rv64` and `fw-rv64-nobss` are the same program; the second leaves out the loop that clears `.bss`. Both start with `.bss` filled with 0xA5 (`dirtyBss`, which stands in for the RAM of a real chip: after a reset it holds what the last run left, after power-up it holds noise). Results (`python3 rvrun.py`, QEMU 10.2.1):

- `fw-rv64`: `bss: 16 of 16 words are zero`.
- `fw-rv64-nobss`: `bss: 0 of 16 words are zero`: every word is `0xA5A5A5A5`.

A C or Zig program is entitled to assume that a variable with no initializer is zero; the compiler keeps that promise by *not storing* anything, and only the startup code keeps it for real. On QEMU the bug would be invisible without `dirtyBss`, because QEMU's RAM starts zeroed: a program that works on the emulator and fails on the board is the usual way this bug is found. (The same applies to `.data`: if the copy from flash is missing, `counter` starts as garbage instead of 41; on the RISC-V firmware the copy is a no-op because the image is loaded where it runs, and on the AVR and Cortex-M startups it is a real loop.)
