# Chapter 30, exercise 6 - the same C for RV32 and RV64

`clang --target=riscv32 -march=rv32im` and `clang --target=riscv64 -march=rv64im` (clang 21.1.8) compile

```c
long long mul64(long long a, long long b) { return a * b; }
long long big(void) { return 0x123456789LL; }
```

| | RV64 (`lp64`) | RV32 (`ilp32`) |
|---|---|---|
| `mul64` | `mul a0, a1, a0` / `ret`: **one** instruction, a register is 64 bits wide | six instructions: `mul`, `mulhu`, `mul`, `add`, `add`, `mul`. A 64-bit number is two registers (`a0`/`a1` and `a2`/`a3`), and the product needs the *high* half of a 32 x 32 multiply (`mulhu`) |
| `big` | `lui`, `addi`, `slli`, `addi`: four instructions to build a 33-bit constant | `lui`, `addi`, and `li a1, 1`: the low 32 bits in `a0`, the high word in `a1` |
| `long` | 64 bits | 32 bits |

What stays the same: the instruction formats, the register names, the calling convention's roles (`a0`-`a7`, `s0`-`s11`, `ra`, `sp`), `ret`. What changes is **XLEN**, the width of the integer registers, and with it the width of `long` and of pointers.
`check_ch30.py` repeats the compilation and checks that `mulhu` appears in the RV32 output and not in the RV64 output.
