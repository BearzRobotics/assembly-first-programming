# Independent challenge: a runtime that prints in hexadecimal

`challenge_rt_hex.zig` is a drop-in replacement for the chapter's `rt.zig`: it exports `_start` and `zc_print` and nothing else. The compiler output needs no change (it only says `call zc_print`), so the link line is the same with `rt_hex.o` instead of `rt.o`: `ld -o prog prog.o rt_hex.o`. For `print(255); print(-1); print(0);` the program prints `0xff`, `0xffffffffffffffff` and `0x0`. The checker builds it and compares.
