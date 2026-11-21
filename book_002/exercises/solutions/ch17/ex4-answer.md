# Chapter 17, exercise 4: static against dynamic

| measurement (same `lazy.c`)         | `lazy` (dynamic) | `lazy_static`   |
|-------------------------------------|------------------|-----------------|
| `file`                              | dynamically linked | statically linked |
| size in bytes (this toolchain)      | 12,480           | 816,880         |
| `NEEDED` entries                    | 1 (`libc.so.6`)  | 0               |
| `R_X86_64_JUMP_SLOT` relocations    | 1 (`puts`)       | 0               |
| `R_X86_64_IRELATIVE` relocations    | 0                | 22              |
| symbols in `nm` (not stripped)      | see check        | 1,925           |

`IRELATIVE` relocations are the static program's version of lazy resolution: the symbol is an `STT_GNU_IFUNC` (for example `memcpy`, which has an
implementation per CPU feature level), and the start-up code calls its resolver function to choose the implementation, so even a static program has
a small loader inside it (`apply_irel`).

`LD_PRELOAD=./out/libshim_time.so ./out/clock` prints `year 1970`; the same on `clock_static` prints `year 2026`: nothing is loaded before a static
program's libc, because its libc is inside it. For analysis, the lesson is the other half: a static stripped program has no import table, so its libc
functions have to be recognized by their bodies (Chapter 11).
