# Chapter 5 — Decisions and Flags

**Prerequisites:** Chapters 3–4 (bits, signed vs unsigned, registers, `add`/`sub`).

**By the end of this chapter you can:**
- Explain what the four main flags record: `ZF`, `SF`, `CF`, `OF`.
- Use `cmp` and conditional jumps to make decisions.
- Choose between the signed and unsigned versions of a jump, and say why they differ.
- Use `and`, `or`, `xor`, `not`, and `test` on bits.
- Compute an ability-score modifier (OSE milestone).

## 5.1 Jumps change the instruction pointer

Until now the CPU ran instructions strictly in order. A **jump** instead sets the instruction pointer somewhere else. `jmp label` always jumps; a **conditional jump** jumps only if some condition holds, otherwise execution falls through to the next instruction. That is the only mechanism assembly has for `if`, `else`, and (next chapter) loops.

## 5.2 Flags

> **Cheat sheet.** Appendix C §C.3 (the flags and their bit numbers) and Appendix B §B.7 (which instructions change which flags).

How does a conditional jump know the condition? Many instructions record facts about their result in the **flags register** (`rflags`). Each flag is one bit:

| Flag | Name | Set (1) when… |
|---|---|---|
| `ZF` | zero | the result was zero |
| `SF` | sign | the result's top bit is 1 (negative if read as signed) |
| `CF` | carry | an **unsigned** result did not fit (carry out / borrow) |
| `OF` | overflow | a **signed** result did not fit |

`add`, `sub`, `cmp`, `and`, `or`, `xor`, `test`, `inc`, `dec` and others update flags. `mov` does not. (Which flags exactly each instruction changes is listed in the Intel manual; §5.9.)

> **Look it up.** The flags are defined in [Intel SDM](https://cdrdv2.intel.com/v1/dl/getContent/671200) Vol. 1, §3.4.3 *EFLAGS Register* and §3.4.3.1 *Status Flags*. Each instruction's Vol. 2 entry ends with *Flags Affected*: compare *ADD—Add* and *CMP—Compare Two Operands* with *MOV—Move* (which affects none).

## 5.3 `cmp` and conditional jumps

> **Cheat sheet.** Appendix C §C.4: every conditional jump, its alternative names, and the flags it tests.

`cmp a, b` computes `a − b`, **throws the result away**, and keeps only the flags. A conditional jump then reads them:

```gas
cmp   eax, 9
jb    .L_low        # jump if eax < 9 (unsigned)
```

> **Look it up.** [Intel SDM](https://cdrdv2.intel.com/v1/dl/getContent/671200) Vol. 2, *Jcc—Jump if Condition Is Met*, *JMP—Jump*, *CMP—Compare Two Operands*. The *Jcc* entry has the full table of conditional jumps and the flags each tests. Local labels: this book names them with a leading dot, such as `.low`, and the conversion to `.L<function>_low` is explained in Appendix B §B.10; the GNU assembler manual's [Symbol Names](https://sourceware.org/binutils/docs/as/Symbol-Names.html) covers the underlying rule.

The jump names are mnemonics for flag conditions:

| Meaning (after `cmp a, b`) | Unsigned | Signed |
|---|---|---|
| a = b | `je` / `jz` | `je` / `jz` |
| a ≠ b | `jne` / `jnz` | `jne` / `jnz` |
| a > b | `ja` (above) | `jg` (greater) |
| a ≥ b | `jae` | `jge` |
| a < b | `jb` (below) | `jl` (less) |
| a ≤ b | `jbe` | `jle` |

Equality does not depend on signedness, but order does, as the next section shows.

## 5.4 Signed or unsigned? The CPU only has flags

From Chapter 3: the bits `0xFFFFFFFF` are 4,294,967,295 unsigned but −1 signed. So is `0xFFFFFFFF` bigger than 1? It depends on which question you ask. File: [`cmpdemo.asm`](cmpdemo.asm).

```gas
    mov   eax, -1
    mov   ebx, 1
    xor   edi, edi
    cmp   eax, ebx
    jbe   .L_not_above       # unsigned test
    or    edi, 1
.L_not_above:
    cmp   eax, ebx           # compare again: `or` changed the flags
    jle   .L_not_greater     # signed test
    or    edi, 2
.L_not_greater:
    ...
```

```console
$ make && ./cmpdemo; echo $?
1
```

Exit status 1: the unsigned test said "above" (bit 0 set) and the signed test said "not greater" (bit 1 clear). Same bits, same `cmp`, different answers. Unsigned jumps read `CF` (and `ZF`); signed jumps read `SF`, `OF` (and `ZF`). Look at the flags in the debugger. LLDB shows the flags register as one number, so you read the bits yourself (the bit numbers are in Appendix C §C.3): bit 0 is `CF`, bit 2 `PF`, bit 6 `ZF`, bit 7 `SF`, and bit 11 `OF`.

```console
(lldb) breakpoint set -f cmpdemo.asm -l 15     # just before the cmp
(lldb) run
(lldb) register read rflags
  rflags = 0x0000000000000246
(lldb) si                                      # run the cmp
(lldb) register read rflags
  rflags = 0x0000000000000282
```

Before the `cmp`: `0x246` is `10 0100 0110` in binary, which has bits 2 (`PF`), 6 (`ZF`), and 9 (`IF`, ignore) set, left over from the `xor` above. After it: `0x282` is `10 1000 0010`, which has bit 7 (`SF`) set and bit 0 (`CF`) and bit 11 (`OF`) clear. So `CF = 0` and `ZF = 0` means "above" for the unsigned test, but `SF ≠ OF` means "not greater" for the signed test. (GDB prints the same two values decoded: `info registers eflags` shows `[ PF ZF IF ]` and `[ SF IF ]`.)

`-1 − 1` = `0xFFFFFFFE`, which has its top bit set (`SF`). No unsigned borrow occurred (`CF` is clear). That is why the unsigned test is "above", and the signed test (`SF` ≠ `OF`) is "less".

**Rule:** you decide signedness when you pick the jump. Use `ja/jb…` for counts, sizes, and addresses; `jg/jl…` for values that can be negative. Mixing them up is a classic source of bugs.

## 5.5 Boolean logic on bits

> **Look it up.** [Intel SDM](https://cdrdv2.intel.com/v1/dl/getContent/671200) Vol. 2, *AND—Logical AND*, *OR—Logical Inclusive OR*, *XOR—Logical Exclusive OR*, *NOT—One's Complement Negation*, *TEST—Logical Compare*. Binary literals (`0b1010`): [Integers](https://sourceware.org/binutils/docs/as/Integers.html).

File: [`logic.asm`](logic.asm). The bitwise instructions work on every bit position independently:

| Instruction | Effect | Use |
|---|---|---|
| `and a, b` | 1 only where both are 1 | **mask**: keep selected bits |
| `or a, b` | 1 where either is 1 | **set** bits |
| `xor a, b` | 1 where they differ | **flip** bits |
| `not a` | flip every bit | |
| `test a, b` | like `and`, but only sets flags | check bits without changing `a` |

With `eax = 0b11001100`:

```text
and eax, 0x0F   →  0b00001100  (12)
or  ebx, 0x0F   →  0b11001111  (207)
xor ecx, 0xFF   →  0b00110011  (51)
```

`test esi, 1` checks the lowest bit: for 7 (odd) the result is non-zero, `ZF` is clear, and `jz` is not taken; for 8 (even) `ZF` is set. The program exits 1 for odd, 0 for even. (This is also how `xor eax, eax` clears a register: every bit is the same as itself, so every bit becomes 0.)

## 5.6 OSE milestone: ability-score modifiers

File: [`projects/ose-character-manager/ch05-modifier/modifier.asm`](../../projects/ose-character-manager/ch05-modifier/modifier.asm)

> **Simplified rule.** Old-School Essentials gives modifiers based on ability scores, but the exact table is not reproduced here. This book uses its own simplified rule: **3–8 → −1, 9–12 → 0, 13–18 → +1.** (The book is not a rules reference; consult the real rules for play.)

The program reads one score from memory, picks a message with two comparisons, and prints it. Because we cannot yet turn a number into text, the program picks one of three prepared strings:

```gas
    movzx eax, byte ptr [rip + score]
    cmp   eax, 9
    jb    .L_low            # score < 9
    cmp   eax, 13
    jae   .L_high           # score >= 13
    ...                      # otherwise 9..12
```

```console
$ make && ./modifier
Modifier: +1
```

Change `score: .byte 13` and rebuild. Tested: 3 and 8 print `-1`; 9 and 12 print `0`; 13 and 18 print `+1`. Note the boundaries, 8/9 and 12/13: the choice between `jb` and `jbe` decides which side a boundary value lands on. Chapter 6 revisits this kind of off-by-one.

## 5.7 Guided exercises

1. Run `modifier` with scores 3, 8, 9, 12, 13, and 18. Do the outputs match the rule?
2. In `cmpdemo.asm`, change `mov eax, -1` to `mov eax, 5`. Predict the exit status before running. Why do both tests now agree?
3. In `logic.asm`, change `mov esi, 7` to `mov esi, 8`. What is the exit status, and which flag changed?

## 5.8 Independent challenge

Extend the modifier rule to five tiers: **3–5 → −2, 6–8 → −1, 9–12 → 0, 13–15 → +1, 16–18 → +2.** You will need two more message strings and a chain of `cmp`/`jb`. Test every boundary (5/6, 8/9, 12/13, 15/16).

## 5.9 Broken program

[`debugging/broken/05-stale-flags/`](../../debugging/broken/05-stale-flags/) prints `Modifier: +1` for a score of 9, which should give `0`. The comparison and jump both look right. Use the debugger to watch the flags register between the `cmp` and the jump, then write a root-cause explanation.

## 5.10 Documentation exercise

In the Intel manual, Volume 2, find the `Jcc` entry (the table of conditional jumps). For `JL`, `JGE`, `JA`, and `JB`, write down which flags each tests. Then find `ADD` and read its "Flags Affected" section; compare it with `MOV`.

## 5.11 Summary

- Flags record facts about the last arithmetic or logic result; conditional jumps read them.
- `cmp a, b` is a `sub` that keeps only the flags.
- Signed and unsigned comparisons need different jumps because they read different flags.
- Nothing that changes flags may sit between a `cmp` and the jump that depends on it.
- `and`, `or`, `xor`, `not`, `test` are the bit toolkit.

## 5.12 Transfer

*Checked:* the code and results below come from `ch05` files in [`reference/language-checks/`](../../reference/language-checks/) (rerun with `make`); tested with GCC 15.2, rustc 1.99.1, Zig 0.17.0, Python 3.14.4.

Every `if`, `while`, and `&&` in a high-level language becomes compare-and-jump like this. The signed/unsigned choice of §5.4 shows up in every language, handled differently. Comparing `int` −1 with `unsigned` 1:

- **C** silently picks the unsigned reading: `-1 < 1u` evaluated to **0**. GCC with `-Wextra` warns (`comparison of integer expressions of different signedness`). In the generated code the comparison of an `int` with an `unsigned` ends in `setb` (unsigned "below"), while `int < int` ends in `setl` (signed "less"). That is the `jb` versus `jl` of §5.3.
- **Python** has one kind of integer: `-1 < 1` is `True`.
- **Rust** refuses to compile it: `error[E0308]: mismatched types`; you must convert one side explicitly.
- **Zig** compiled `a < b` for an `i32` and a `u32` and gave `true`: it compares the values, not the bit patterns.

**OSE milestone:** ability-score modifiers (simplified rule), as a standalone program; they are folded into the sheet in Chapter 10.
