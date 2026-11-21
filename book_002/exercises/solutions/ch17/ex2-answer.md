# Chapter 17, exercise 2: is the GOT already filled in at `main`?

`lazy_now` was linked with `-z now`: `readelf -d` shows `FLAGS BIND_NOW`, and its only PLT relocation is `puts` at GOT slot `0x403fe8`
(`readelf -r`, `R_X86_64_JUMP_SLOT`). `ex2.gdb` (written by `check_ch17.py` with that slot address) stops at `main` and reads the slot:

* in `lazy` (lazy binding) the slot holds `0x401036`, the second instruction of the `puts@plt` stub, and changes only at the first call;
* in `lazy_now` the slot already points into libc when `main` starts (`info symbol` says `puts in section .text of .../libc.so.6`).

So with `BIND_NOW` there is no lazy-binding work at the first call, and the `push`/`jmp` after the stub's first `jmp` are never used.
The same holds for `pie_hello` (Ubuntu links position-independent programs with `-z now`: `FLAGS_1: NOW PIE`).
Relocations of `pie_hello`: 5 `GLOB_DAT`, 1 `JUMP_SLOT`, 3 `RELATIVE` (`readelf -r out/pie_hello`).
