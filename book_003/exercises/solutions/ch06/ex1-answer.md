# Exercise 1: a dynamically linked program and a static one

`layout` and `vmmap` are Zig programs linked without libc, so they are small: one text mapping, one rodata, one data, a bss.
A program that uses the C library has a mapping set for **every shared library**, each with the same four-way split, plus the
dynamic loader. Start `sleep 30` in the background and ask `vmmap --summary` and `vmmap` about it:

- the executable (`sleep`) and **`libc.so.6`** each appear as several mappings: read-only (`r--p`, the ELF headers and read-only
  data), executable (`r-xp`, the code), read-only again (relro) and read-write (`rw-p`, the data);
- the dynamic loader `ld-linux-x86-64.so.2` has the same set;
- `[heap]`, `[stack]`, `[vvar]` and `[vdso]` are there as for any process.

`check_ch06.py` starts a `sleep`, reads the maps through `vmmap`, and asserts: a `[stack]`, a text region and a data region
for the libc, and more regions than the static `layout`. (The exact counts depend on the distribution's libc: they are not pinned.)
