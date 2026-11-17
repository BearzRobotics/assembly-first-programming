# Chapter 31, exercise 3 - one instruction changes

Assembling `add3.riscv64.s` for `riscv32`:

```console
$ llvm-mc -filetype=obj -triple=riscv32 add3.riscv64.s -o /dev/null
add3.riscv64.s:3:5: error: instruction requires the following: RV64I Base Instruction Set
    addw  a0, a0, a1
```

`addw` ("add word") exists only on a 64-bit RISC-V: it adds the low 32 bits of two 64-bit registers and sign-extends the 32-bit
result to 64 bits. On RV32 the registers are 32 bits wide, so the plain `add` already does that job and there is no `addw`.
[`ex3-add3.riscv32.s`](ex3-add3.riscv32.s) uses `add`:

| | RV64 | RV32 |
|---|---|---|
| bytes | `3b05b500 3b05c500 67800000` | `3305b500 3305c500 67800000` |
| size | 12 bytes | 12 bytes |

Same size (every instruction is 4 bytes); the opcode field changes from `0x3b` (OP-32) to `0x33` (OP) in the first byte, and
`ret` is unchanged. `check_ch31.py` assembles both and compares these bytes.
