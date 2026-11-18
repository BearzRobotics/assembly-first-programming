# Chapter 4 — Registers, Memory, and Instructions

**Prerequisites:** Chapters 2–3.

**By the end of this chapter you can:**
- Name the x86-64 general-purpose registers and their smaller parts.
- Read an instruction's operands and tell registers, immediates, and memory apart.
- Load from and store to memory with `mov`, and choose the operand size.
- Use `add`, `sub`, `inc`, `dec`, `imul`, and `div`.
- Print a fixed character sheet (OSE Checkpoint A).

## 4.1 General-purpose registers

> **Cheat sheet.** Appendix C §C.1 (the full table of 64-, 32-, 16-, and 8-bit names, and each register's usual role) and §C.2 (a diagram of how they overlap).

x86-64 has sixteen 64-bit general-purpose registers. Each can also be used in smaller pieces:

| 64-bit | 32-bit | 16-bit | 8-bit (low) |
|---|---|---|---|
| `rax` | `eax` | `ax` | `al` |
| `rbx` | `ebx` | `bx` | `bl` |
| `rcx` | `ecx` | `cx` | `cl` |
| `rdx` | `edx` | `dx` | `dl` |
| `rsi` | `esi` | `si` | `sil` |
| `rdi` | `edi` | `di` | `dil` |
| `rbp` | `ebp` | `bp` | `bpl` |
| `rsp` | `esp` | `sp` | `spl` |
| `r8`–`r15` | `r8d`–`r15d` | `r8w`–`r15w` | `r8b`–`r15b` |

Most are interchangeable scratch space, but some have special jobs: `rsp` is the stack pointer (Chapter 9), and the system-call ABI expects particular registers (Chapter 2). A few instructions use particular registers *implicitly*; you will meet one below (`div`).

**Writing to a part:** this has a rule that surprises everyone once.

- Writing a **32-bit** register (`mov eax, 5`) **zeroes the upper 32 bits** of `rax`.
- Writing a **16- or 8-bit** part (`mov al, 5`) **leaves the rest unchanged**.

That is why compilers and this book prefer `mov eax, 60` to `mov rax, 60`: it is shorter and has the same effect.

> **Look it up.** Register names and sizes: [Intel SDM](https://cdrdv2.intel.com/v1/dl/getContent/671200) Vol. 1, §3.4.1 *General-Purpose Registers*, esp. §3.4.1.1 *General-Purpose Registers in 64-Bit Mode* (which also states the 32-bit zeroing rule).

## 4.2 Reading an instruction

```gas
add   eax, ebx          # eax = eax + ebx
mov   ecx, 6            # ecx = 6
mov   al, [rip + scores] # al = the byte stored at address "scores"
```

The pattern is `instruction destination, source`. The destination comes first. Operands come in three kinds:

- **Register:** `eax`
- **Immediate:** a number written in the instruction itself, like `6` or `0x80`
- **Memory:** an address in square brackets, like `[rip + scores]` or `[rip + scores + 2]`, or `[rsi + 2]` when the address is in a register

An instruction may have at most one memory operand. Brackets mean *"the contents at this address"*. Without brackets, a plain number or register is the value itself, and a **name** needs the word `offset` to mean its address: `mov rsi, offset scores` loads the address of `scores` into `rsi`, while `mov al, [rip + scores]` loads the byte stored there.

Why `rip + scores`? The address of `scores` is a fixed number, but the instruction does not store that number; it stores the **distance from the instruction itself** to `scores`, and the CPU adds it to `rip`. This is called **RIP-relative addressing**, and it is how compilers address variables, so we use it for every variable in this book (§24.5 shows what the assembler produces, and why). When the address is in a register you write the register instead: `[rsi]`, `[rsi + 2]`, `[rsi + rcx*4]`. (Writing `[scores]` alone also assembles; it embeds the absolute address. It works in our programs but is not the habit we want.)

> **Look it up.** Intel-syntax memory operands in the GNU assembler (which `llvm-mc` follows): [i386-Syntax](https://sourceware.org/binutils/docs/as/i386_002dSyntax.html), and the [llvm-mc guide](https://llvm.org/docs/CommandGuide/llvm-mc.html). Instructions: [Intel SDM](https://cdrdv2.intel.com/v1/dl/getContent/671200) Vol. 2, *MOV—Move*, *MOVZX—Move With Zero-Extend*, *MOVSX/MOVSXD—Move With Sign-Extension*.

### Operand size

The register (or a size keyword) says how many bytes to move. `mov al, [rip + scores]` moves one byte; `mov eax, [rip + scores]` moves four. When no register fixes the size (for example, storing a constant to memory) you must say it: `mov byte ptr [rip + scores], 12`, `mov dword ptr [rip + x], 7`. The keywords are `byte ptr`, `word ptr`, `dword ptr`, and `qword ptr` (1, 2, 4, 8 bytes); `ptr` is required in `llvm-mc`.

### Loading a small value into a larger register

`movzx` ("move with zero extension") loads a byte (or word) and pads with zeros:

```gas
movzx eax, byte ptr [rip + scores] # eax = the byte at scores, upper bits zero
```

Its sibling `movsx` extends the *sign* bit, so that a signed `-1` byte becomes a signed `-1` in 32 bits. Use `movzx` for unsigned data, `movsx` for signed.

## 4.3 Arithmetic

> **Cheat sheet.** Appendix B §B.2 to §B.4: moving data, arithmetic, and logic instructions, each with a tested example.

| Instruction | Effect |
|---|---|
| `add a, b` | a = a + b |
| `sub a, b` | a = a − b |
| `inc a` / `dec a` | a = a ± 1 |
| `imul a, b` | a = a × b (signed multiply; low half of the result) |
| `xor a, a` | a = 0 (a short, common way to clear a register) |
| `div b` | unsigned divide `edx:eax` by `b`; quotient → `eax`, remainder → `edx` |

`div` is unusual. The 32-bit form divides the 64-bit number made of **`edx` (high half) and `eax` (low half)** by its operand. Always clear `edx` first, or `div` will divide a gigantic number and fail (see §4.7).

> **Look it up.** [Intel SDM](https://cdrdv2.intel.com/v1/dl/getContent/671200) Vol. 2, *ADD—Add*, *SUB—Subtract*, *INC—Increment by 1*, *DEC—Decrement by 1*, *IMUL—Signed Multiply*, *DIV—Unsigned Divide*, *XOR—Logical Exclusive OR*. Each entry lists operands, an *Operation* section, and *Flags Affected*. The implicit use of `edx:eax` is in the `DIV` entry.

### Results wider than a register

Adding two 64-bit numbers can give a 65-bit answer, and multiplying them can give 128 bits. The CPU handles this by using **two registers** for the result, `rdx:rax` (high half in `rdx`), the same pair that `div` uses for its dividend. File: [`wide.asm`](wide.asm) tries each instruction and checks the answer itself: it exits with 0 if every value is right, or with the number of the first check that failed (`make test` runs it).

| Instruction | Effect | Checked example |
|---|---|---|
| `mul b` | **unsigned** `rdx:rax = rax × b` | `0xFFFFFFFFFFFFFFFF × 2` = `rdx = 1`, `rax = 0xFFFFFFFFFFFFFFFE` |
| `imul b` (one operand) | the **signed** version: `rdx:rax = rax × b` | `-3 × 5` = `rax = -15`, `rdx = -1` (all ones: the sign, extended) |
| `neg a` | a = −a (two's complement, Chapter 3: invert and add 1) | `5` → `-5` |
| `cqo` | copy the sign bit of `rax` through all of `rdx` (`cdq` for `eax` → `edx`) | `rax = -17` → `rdx = -1` |
| `idiv b` | **signed** divide `rdx:rax` by `b`: quotient → `rax`, remainder → `rdx` | `-17 ÷ 5` = `-3` remainder `-2` (rounded toward zero) |
| `adc a, b` / `sbb a, b` | add / subtract **plus the carry flag** | the 128-bit example below |
| `movsx a, b` | copy a smaller register into a larger one, **extending the sign** | byte `0xFF` → `ecx = 0xFFFFFFFF` |

(Compare `imul a, b` above, the two-operand form, which keeps only the low half of the product and is what you use when the answer fits.)

Signed division needs `cqo` first for the same reason unsigned division needs `edx` cleared: `idiv` divides the *whole* `rdx:rax`, so `rdx` must hold the sign of `rax`, not leftover bits. `movsx` against `movzx` is the signed/unsigned choice of Chapter 3 again: the byte `0xFF` becomes −1 or 255 depending on which you pick.

**Numbers bigger than a register: `adc` and `sbb`.** To add two 128-bit numbers, add the low halves with `add`; if that overflowed, the carry flag is set. Then add the high halves with `adc`, "add with carry", which adds the carry flag as well. The program does `1:FFFFFFFFFFFFFFFF + 1`:

```gas
    mov   rdx, 1                # the 128-bit number 1:FFFFFFFFFFFFFFFF  (high:low)
    mov   rax, -1
    add   rax, 1                # low half: FFFFFFFFFFFFFFFF + 1 = 0 and a CARRY
    adc   rdx, 0                # high half: 1 + 0 + carry = 2
```

The result is `2:0000000000000000`. Subtraction works the same way with `sub` and `sbb` ("subtract with borrow"). This is how a computer adds numbers of any length: one register-sized piece at a time, passing the carry up the chain, exactly like carrying in a column sum on paper (Chapter 3). It is also why `inc` and `dec` leave the carry flag alone: a counter must not disturb a carry that is waiting for an `adc`.

> **Look it up.** [Intel SDM](https://cdrdv2.intel.com/v1/dl/getContent/671200) Vol. 2: *MUL—Unsigned Multiply*, *IMUL—Signed Multiply* (it has the one-, two-, and three-operand forms), *IDIV—Signed Divide*, *CWD/CDQ/CQO—Convert Word to Doubleword/Convert Doubleword to Quadword*, *ADC—Add with Carry*, *SBB—Integer Subtraction with Borrow*, *NEG—Two's Complement Negation*, *MOVSX/MOVSXD—Move With Sign-Extension*.

## 4.4 The program: sum and average

File: [`scores.asm`](scores.asm). It stores six ability scores (original example values) as bytes, adds them, and divides by 6:

```gas
.data
scores: .byte 10, 12, 14, 9, 15, 11 # STR INT WIS DEX CON CHA, one byte each

.text
_start:
    movzx eax, byte ptr [rip + scores] # eax = 10
    movzx ebx, byte ptr [rip + scores + 1]
    add   eax, ebx                  # eax = 22
    ...                              # (four more loads and adds, see file)
    mov   ecx, 6                    # divisor
    xor   edx, edx                  # edx = 0
    div   ecx                       # eax = quotient, edx = remainder
    mov   edi, eax                  # exit status = the average
    mov   eax, 60
    syscall
```

<!-- run: echo '$ ./scores; echo $?'; ./scores; echo $? -->
```console
$ make
$ ./scores; echo $?
11
```

We have no way to print numbers yet (Chapter 8), so the result is reported through the exit status, which `echo $?` shows. This limits us to 0–255, which is fine here.

`[scores + 2]` means "two bytes after the start of `scores`", which is the third score. Chapter 7 generalizes this into array indexing.

## 4.5 Observe: watch it compute

Step through in LLDB, with a breakpoint just before the division. `breakpoint set -f FILE -l LINE` (short form `b scores.asm:25`) stops at a source line; `run` starts the program; `p/d` prints a register as a signed decimal number (LLDB's plain `p` shows registers in hex):

```console
$ lldb ./scores
(lldb) breakpoint set -f scores.asm -l 25
(lldb) run
(lldb) p/d $eax
(unsigned int) 71
(lldb) si
(lldb) si
(lldb) si
(lldb) p/d $eax
(unsigned int) 11
(lldb) p/d $edx
(unsigned int) 5
```

<!-- expect: make -s lldb.out; cat lldb.out => (unsigned int) 71 -->
<!-- expect: make -s lldb.out; cat lldb.out => (unsigned int) 11 -->
<!-- expect: make -s lldb.out; cat lldb.out => (unsigned int) 5 -->

71 ÷ 6 = 11 remainder 5, with `div` delivering both at once. (If your line numbers differ after edits, pick the line of `mov ecx, 6` from the source listing LLDB prints at each stop. In GDB the same session is `break 25`, `run`, `p $eax`, `stepi`, and `p $edx`.)

## 4.6 OSE Checkpoint A: a fixed character sheet

File: [`projects/ose-character-manager/checkpoint-a/sheet.asm`](../../projects/ose-character-manager/checkpoint-a/sheet.asm)

The first milestone of the character manager just prints a hard-coded sheet using the `write` call you already know:

<!-- run: make -s -C ../../projects/ose-character-manager/checkpoint-a >/dev/null && ../../projects/ose-character-manager/checkpoint-a/sheet -->
```console
$ make && ./sheet
=== Character Sheet ===
Name:  Brannoc Thistledown
Class: Fighter    Level: 1
-----------------------
STR 10   INT 12   WIS 14
DEX  9   CON 15   CHA 11
```

Everything is typed in by hand (the character is invented for this book). Over the next chapters the numbers will be stored as data, then computed, then entered by the user.

## 4.7 Guided exercises

1. Change the scores in `scores.asm` so the average is 13 (try 12, 13, 14, 15, 12, 12, and check). Predict the remainder first.
2. Replace `add eax, ebx` with `sub` somewhere. Predict the new exit status, then run.
3. Use `imul` to compute double the strength score and report it as the exit status. (Look up `imul` operand forms: `imul eax, ebx` is enough.)
4. In a scratch program, run `mov rax, -1`, then `mov eax, 5`, then `p/x $rax` in the debugger. Repeat with `mov ax, 5` instead of `mov eax, 5`. Explain why the two results differ (see §4.1).

## 4.8 Independent challenge

Compute the **remainder** another way: after the `div`, multiply the quotient by 6 using `imul`, subtract that from the total with `sub`, and exit with the result. It must equal what `div` put in `edx` (5). You will need to keep the total somewhere safe before dividing. Which register will you use?

## 4.9 Broken program

[`debugging/broken/04-division/`](../../debugging/broken/04-division/) crashes with `Floating point exception`, although it contains no floating-point numbers. Use the debugger to find the instruction that faults and the register values at that moment, then write a root-cause explanation. Hint: the diagnosis is about what `div` uses *implicitly* (§4.3).

## 4.10 Documentation exercise

The authoritative reference for every instruction is the *Intel® 64 and IA-32 Architectures Software Developer's Manual*, Volume 2 (the instruction set reference). Search it for `DIV`, find the table of operand sizes and implicit registers, and confirm what §4.3 says about `edx:eax`. Do not read the whole entry; find that table. (You will practice navigating manuals properly in Chapter 23.)

## 4.11 Summary

- Sixteen 64-bit registers, each with 32-, 16-, and 8-bit parts; 32-bit writes clear the upper half.
- Instructions are `op destination, source`; operands are registers, immediates, or memory in brackets.
- Operand size comes from the register or a keyword (`byte`, `word`, `dword`, `qword`).
- `add`, `sub`, `inc`, `dec`, `imul`, `div` do arithmetic; `div` uses `edx:eax` implicitly. `mul`/`idiv` use `rdx:rax`, and `adc`/`sbb` carry the carry flag into the next piece of a number wider than a register.

## 4.12 Transfer

*Checked:* the code and results below come from `ch04` files in [`reference/language-checks/`](../../../reference/language-checks/) (rerun with `make`); tested with GCC 15.2, rustc 1.99.1, Zig 0.17.0, Python 3.14.4.

In C, `int total = a + b;` compiles to a few `mov` and `add` instructions on registers (at `-O0`) or to a single `lea eax, [rdi+rsi]` (at `-O2`; see Appendix E §E.5).

For **division by zero** the languages differ in what they do *before* reaching the `div`/`idiv` instruction you met in this chapter. In each program the zero was a run-time value (so the compiler could not reject it in advance):

| Language | What happened |
|---|---|
| **C** | no check: the compiler emitted `cdq` and `idiv DWORD PTR -4[rbp]`, the CPU faulted, and the shell reported `Floating point exception` (exit status 136, which is 128 + signal 8) |
| **Python** | `ZeroDivisionError: division by zero` |
| **Rust** | `panicked ... attempt to divide by zero` (the compiler inserted a check before the division) |
| **Zig** | `panic: division by zero` |

That is the choice this chapter's broken program (§4.9) made visible: let the hardware fault happen (C), or test first and report it in the language's own way (the other three).

**OSE milestone:** Checkpoint A (fixed character sheet).
