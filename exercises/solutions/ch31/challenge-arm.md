# Chapter 31, independent challenge - the six questions for 32-bit ARM Linux (and, shorter, 32-bit MIPS Linux)

**What was run and what was not.** Everything below was assembled with `llvm-mc`, linked with `ld.lld` and disassembled with
`llvm-objdump` on an x86-64 machine. **Nothing was run**: there is no ARM or MIPS machine or emulator here. Statements marked
(manual) come from a document, not from an experiment.

## 32-bit ARM (the A32 instruction set, Linux EABI)

1. **Unit of execution and start.** A process from a 32-bit ELF file; `Machine: ARM`; entry point `_start`. (Checked: `llvm-readelf -h exit7.arm`.)
2. **Registers.** `r0`-`r12`, `sp` (`r13`), `lr` (`r14`, the return address), `pc` (`r15`: it can be written, so `mov pc, lr` returns), and `cpsr` (flags). 32 bits each. (manual: Arm ARM, A32 chapter)
3. **Memory.** A virtual address space of 32 bits; load/store architecture (`ldr`, `str`). `ld.lld` places the program near `0x20000` (entry `0x200b4`; see `llvm-readelf -l`).
4. **I/O and exit.** From `man 2 syscall` (checked by `check_ch31.py`): `arm/EABI    swi 0x0    r7    r0    r1`: the instruction (`swi`, today spelled `svc`), the number in `r7`, the result in `r0`. `exit` is number 1 (manual: the kernel's ARM syscall table; the same number as 32-bit x86).
5. **Calling convention.** AAPCS32: arguments in `r0`-`r3` (then the stack), result in `r0`, `r4`-`r11` callee-saved, `lr` holds the return address (manual: *Procedure Call Standard for the Arm Architecture*).
6. **Tools.** `llvm-mc -triple=armv7-linux-gnueabi -mcpu=cortex-a8`, `ld.lld`, `llvm-objdump --mcpu=cortex-a8` (without `-mcpu` the disassembler prints `<unknown>` for `bx lr`: a lesson in itself).

Predictions and results:

| Program | Prediction | Result |
|---|---|---|
| `add3.arm.s` | three 4-byte instructions: `add r0,r0,r1`; `add r0,r0,r2`; `bx lr` | `010080e0 020080e0 1eff2fe1`, 12 bytes (little endian: the first word is `0xe0800001`) |
| `exit7.arm.s` | `mov r0,#7`; `mov r7,#1`; `svc #0` | `0700a0e3 0170a0e3 000000ef`, 12 bytes |

Every A32 instruction starts with a 4-bit **condition field**: `0xe` (`1110`, "always") is the top nibble of each word above (`e0800001`, `e3a00007`, `ef000000`). That is the difference from RISC-V and AArch64's plain encodings: any instruction can be made conditional on a flag, without a branch.

## 32-bit MIPS (o32 ABI, big endian)

1. **Unit and start.** A process from an ELF file; `Machine: MIPS R3000`; entry `__start` (a convention of the MIPS linkers; here set with `-e __start`).
2. **Registers.** 32 of 32 bits: `$zero`, `$v0`-`$v1` (results), `$a0`-`$a3` (arguments), `$t0`-`$t9`, `$s0`-`$s7`, `$sp`, `$ra`. No flags register (as RISC-V).
3. **Memory.** Virtual, 32 bits; load/store.
4. **I/O and exit.** `man 2 syscall`: `mips  syscall  v0  v0  v1  a3  1, 6`: the instruction `syscall`, the number in `$v0`, the result in `$v0`, and an **error flag in `$a3`**: on error the call returns the error number *positive* in `$v0` and sets `$a3` (a different convention from x86-64's "negative result"). `exit` is 4001 (manual: the o32 numbers start at 4000; not checkable on this machine, which has no MIPS headers).
5. **Calling convention.** Arguments in `$a0`-`$a3`, result in `$v0`; the **delay slot**: the instruction after a branch or jump runs before it takes effect.
6. **Tools.** `llvm-mc -triple=mips-linux-gnu`, `ld.lld`, `llvm-objdump`.

| Program | Prediction | Result |
|---|---|---|
| `add3.mips.s` | `addu $v0,$a0,$a1`; `jr $ra`; then in the delay slot `addu $v0,$v0,$a2` | `00851021 03e00008 00461021`, 12 bytes |
| `exit7.mips.s` | `li $a0,7`; `li $v0,4001`; `syscall` | `24040007 24020fa1 0000000c 00000000` (the `li` is an `addiu` from `$zero`; the last word is a `nop`) |
