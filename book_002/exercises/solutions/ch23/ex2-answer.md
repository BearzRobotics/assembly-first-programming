# Chapter 23, exercise 2 — a nine-argument call

`ex2-sum9.c` (nine `int64_t` arguments, argument *k* multiplied by *k*), compiled with `-O1 -fno-asynchronous-unwind-tables -fcf-protection=none -c` for both targets.

Prediction, from the two conventions: System V passes six in registers (`rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9`), so `g`, `h`, `i` are on the stack at `[rsp + 8]`, `[rsp + 0x10]`, `[rsp + 0x18]` (`[rsp]` is the return address). Microsoft x64 passes four in registers (`rcx`, `rdx`, `r8`, `r9`) and puts the shadow space (32 bytes) between the return address and the first stack argument: `e` at `[rsp + 0x28]`, `f` at `[rsp + 0x30]`, `g` at `[rsp + 0x38]`, `h` at `[rsp + 0x40]`, `i` at `[rsp + 0x48]`.

Check: the checker compiles the file for both targets. On Linux the operands are exactly `[rsp + 0x8]`, `[rsp + 0x10]`, `[rsp + 0x18]`. On Windows the offsets I predicted (`0x28` to `0x48`) are **not** what appears: the function begins with `push rdi` and `push rsi` (callee-saved on Windows, and needed for the arithmetic), which move `rsp` down by 16 bytes, so the arguments are read at `[rsp + 0x38]` (`e`), `[rsp + 0x40]` (`f`), `[rsp + 0x48]` (`g`), `[rsp + 0x50]` (`h`) and `[rsp + 0x58]` (`i`). The lesson: the offset in the instruction is relative to the *current* `rsp`; add what the prologue has pushed (here 16) before you subtract the shadow space.

The `sum6`, `make_pair`, `take_triple`, `keep`, `long_bits` and `stats_size` functions of `abi.c`, compiled **on the Windows 11 machine** by its own clang 23.1.5 (`windows/abi.txt`), have the same instructions as the clang 21 cross-compiled ones; `leaf` reserves `0x20` bytes there against `0x28`.
