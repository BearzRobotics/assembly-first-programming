# Chapter 9, exercise 1: the dynamic sections

`readelf -d zig-out/v1/libgreet.so.1.0.0`: `SONAME libgreet.so.1`, `INIT_ARRAY` and `INIT_ARRAYSZ` (8 bytes: one constructor), `FINI_ARRAY` and `FINI_ARRAYSZ` (8 bytes), `RELA`/`RELASZ`/`RELAENT` (the six `RELATIVE` relocations), `SYMTAB`/`STRTAB`/`HASH` or `GNU_HASH`. **No `NEEDED`.**

`readelf -d zig-out/bin/host`: `NEEDED libm.so.6`, `libc.so.6`, `ld-linux-x86-64.so.2`, `libgreet.so.1`; `RUNPATH $ORIGIN/../v1`; `JMPREL`/`PLTRELSZ`/`PLTGOT` (the 98 jump slots); `RELA` (the `GLOB_DAT` entries); no `FLAGS` entry (so lazy binding).

- The library's promise is the **`SONAME`**: "I am `libgreet.so.1`; anything recorded as `libgreet.so.1` may use me".
- The program's request is **`NEEDED libgreet.so.1`**, and `RUNPATH` says where to look first.
- The library has no `NEEDED` because it asks for nothing: it has no undefined symbols (`nm -D` shows no `U` line) since it was written without libc, with raw system calls.
