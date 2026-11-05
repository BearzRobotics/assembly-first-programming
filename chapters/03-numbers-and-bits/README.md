# Chapter 3 — Numbers and Bits

**Prerequisites:** Chapter 2 (you can build a program and step through it in GDB).

**By the end of this chapter you can:**
- Convert small numbers between binary, hexadecimal, and decimal.
- Explain how many values fit in 8, 16, 32, and 64 bits.
- Read the same bits as signed or unsigned, and explain two's complement.
- Recognize overflow and explain what the carry flag records.
- Predict how a multi-byte number is laid out in memory (endianness).

## 3.1 Everything is bits

Memory and registers hold only **bits**: each one is 0 or 1. Eight bits make a **byte**. What a pattern of bits *means* (a number, a letter, an instruction) is decided entirely by the program reading it.

## 3.2 Binary

Decimal uses ten digits and each place is worth ten times the previous. **Binary** uses two digits and each place is worth *two* times the previous:

```text
bit position:   7    6    5    4    3    2    1    0
place value:  128   64   32   16    8    4    2    1
bits:           1    1    0    0    1    0    0    0
```

Add the place values that have a 1: 128 + 64 + 8 = **200**. So 200 is `11001000` in binary. In NASM you can write it as `11001000b`.

**How many values fit?** *n* bits give 2ⁿ patterns:

| Width | Name | Unsigned range |
|---|---|---|
| 8 bits | byte | 0 to 255 |
| 16 bits | word | 0 to 65,535 |
| 32 bits | doubleword | 0 to 4,294,967,295 |
| 64 bits | quadword | 0 to 18,446,744,073,709,551,615 |

## 3.3 Hexadecimal

Long binary strings are hard to read. **Hexadecimal** (hex) uses sixteen digits, `0`–`9` then `A`–`F` (A = 10 … F = 15), and **one hex digit is exactly four bits**. Split a binary number into groups of four:

```text
1100 1000   binary
  C    8    hex      →  0xC8  = 12×16 + 8 = 200
```

NASM and GDB write hex with a `0x` prefix. A byte is always two hex digits, a 64-bit value sixteen.

## 3.4 Signed numbers and two's complement

So far every number was **unsigned** (zero or positive). To store negatives, computers use **two's complement**: the top bit counts as a *negative* place value.

```text
8-bit place values:  -128   64   32   16    8    4    2    1
0x80 = 1000 0000  →  -128 +  0 + ...                    = -128
0xFF = 1111 1111  →  -128 + 64 + 32 + 16 + 8 + 4 + 2 + 1 = -1
```

To negate a number: flip every bit, then add 1. The same bit pattern is therefore *both* a signed and an unsigned number, depending on how the program chooses to read it:

| Bits (8) | Unsigned | Signed |
|---|---|---|
| `0111 1111` | 127 | 127 |
| `1000 0000` | 128 | -128 |
| `1111 1111` | 255 | -1 |

Signed range for *n* bits: −2ⁿ⁻¹ to 2ⁿ⁻¹ − 1 (8 bits: −128 to 127).

The CPU has no idea which interpretation you intend. You choose, by the instructions you use afterward (Chapter 5).

> **Look it up.** [Intel SDM](https://cdrdv2.intel.com/v1/dl/getContent/671200) Vol. 1: §4.2.1 *Integers*, esp. §4.2.1.2 *Signed Integers* (two's complement); §3.4.3 *EFLAGS Register* (the carry flag); §1.3.1 *Bit and Byte Order* (endianness). Section numbers can shift between editions, so search by title. See [`reference/resources.md`](../../reference/resources.md).

## 3.5 Overflow

If a result does not fit in the register width, the extra bits are **discarded**: the number *wraps around*. For 8 bits, 255 + 1 gives 0. There is no error. The CPU records that a carry happened in the **carry flag (CF)**, one bit of the flags register. Chapter 5 puts flags to work.

## 3.6 Observe: bits in registers and memory

> **Cheat sheet.** Appendix C §C.1 and §C.2 (register names and sizes; what a write does to the rest of a register) and Appendix E §E.1 (`p/x`, `p/t`, `x/NFU`).

File: [`bits.asm`](bits.asm). Build with `make`, then open it in GDB with `gdb -q ./bits`, `break _start`, and `run`. We use GDB's `p` (print) command with a format: `p/t` binary, `p/x` hex, `p/d` signed decimal, `p/u` unsigned decimal.

> **Look it up.** GDB's print formats (`/t`, `/x`, `/d`, `/u`, `/c`) are in [Output Formats](https://sourceware.org/gdb/current/onlinedocs/gdb.html/Output-Formats.html); `x/4xb` is explained under [Examining Memory](https://sourceware.org/gdb/current/onlinedocs/gdb.html/Memory.html). NASM number syntax (`0x12`, `0b1010`, `1010b`): [NASM 3.4.1, Numeric Constants](https://www.nasm.us/doc/nasm03.html#section-3.4.1).

### Registers have smaller names

`rax` is 64 bits wide. Its lower parts have their own names: `eax` (low 32 bits), `ax` (low 16), `al` (low 8). The same applies to `rbx` (`ebx`, `bx`, `bl`) and others. Chapter 4 lists them all.

### Overflow

After `mov rax, 200` and `mov rbx, 100`:

```console
(gdb) p/t $rax
$1 = 11001000
(gdb) p/t $rbx
$2 = 1100100
```

Now step over `add al, bl`, an 8-bit addition of 200 + 100:

```console
(gdb) stepi
(gdb) p $al
$3 = 44
(gdb) info registers eflags
eflags         0x203               [ CF IF ]
```

300 needs nine bits (`1 0010 1100`). Only the low eight (`0010 1100` = 44) were kept, and `CF` is set to say a bit was lost. (`IF` is a flag the operating system controls; ignore it.)

### Signed or unsigned: same bits

```console
(gdb) p $rcx          # after mov rcx, -1
$5 = -1
(gdb) p/x $rcx
$6 = 0xffffffffffffffff
(gdb) p/u $rcx
$8 = 18446744073709551615
```

`-1` is all 64 bits set. Likewise, after `mov sil, 0x80`:

```console
(gdb) p/d $sil
$11 = -128
(gdb) p/u $sil
$12 = 128
```

### Endianness: byte order in memory

`word32` holds the 32-bit value `0x12345678`. A 32-bit number needs four bytes, and there are two choices for their order. x86-64 uses **little-endian**: the *least significant byte goes at the lowest address*.

```console
(gdb) x/4xb &word32
0x402000 <word32>:	0x78	0x56	0x34	0x12
(gdb) x/xw &word32
0x402000 <word32>:	0x12345678
```

Read byte by byte, memory shows `78 56 34 12`, but when the CPU loads all four bytes into a register it reassembles them as `0x12345678`. You will see reversed bytes whenever you dump memory; do not be alarmed. (*Big-endian* machines, and network protocols, use the opposite order.)

## 3.7 Guided exercises

1. Convert by hand, then check with `p/t` and `p/x` in GDB (use `p/t 77`): 77 to binary, `0b10110110` to decimal, `0xFA` to decimal.
2. What are the signed and unsigned values of the 8-bit pattern `0xF0`? Work them out, then confirm using `mov sil, 0xF0` in a scratch program.
3. Change `word32` to `0xAABBCCDD` and predict the byte order `x/4xb` will print before running it.

## 3.8 Independent challenge

In a new program, store a 16-bit value with `dw 0x0102` and a 32-bit value with `dd 1` side by side. Predict the six bytes in memory, then check them with `x/6xb`. Explain each byte. Using only this chapter, no extra tools are needed.

## 3.9 Broken program

[`debugging/broken/03-average/`](../../debugging/broken/03-average/) should exit with 150, the average of 200 and 100. It does not. Use GDB to find where the value goes wrong and write a root-cause explanation that mentions the width of the register and the carry flag.

## 3.10 Documentation exercise

Look up `p` formats in GDB: from inside GDB run `help x` and `help print`, or read "Output Formats" in the GDB manual (`info gdb`, or sourceware.org/gdb/current/onlinedocs/gdb). Find the format letter that prints a value as a character, and use it on `0x48`.

## 3.11 Summary

- Bits have no inherent meaning; programs give them one.
- Hex is a compact way to write binary: one digit = four bits.
- Two's complement lets the same bits be read as signed or unsigned.
- Overflow wraps silently; the carry flag records it.
- x86-64 stores multi-byte numbers little-endian.

## 3.12 Transfer

*Checked:* the code and results below come from `ch03` files in [`reference/language-checks/`](../../reference/language-checks/) (rerun with `make`); tested with GCC 15.2, rustc 1.99.1, Zig 0.17.0, Python 3.14.4.

**C.** `unsigned char` and `signed char` are exactly this distinction: the byte `0xF0` is 240 as an `unsigned char` and −16 as a `signed char`. C defines what *unsigned* arithmetic does when it overflows (`UINT_MAX + 1` is 0), but overflow of a *signed* `int` is **undefined behavior**. An ordinary build happens to wrap like the hardware (`INT_MAX + 1` printed `-2147483648`), but the compiler is allowed to assume it never happens. GCC's undefined-behavior checker reports it when it does:

```text
runtime error: signed integer overflow: 2147483647 + 1 cannot be represented in type 'int'
```

(from `gcc -fsanitize=undefined`), and the option `-fwrapv` tells the compiler "to assume that signed arithmetic overflow of addition, subtraction and multiplication wraps around using twos-complement representation" ([GCC manual, Code Generation Options](https://gcc.gnu.org/onlinedocs/gcc/Code-Gen-Options.html)).

**Python** integers do not overflow: the language uses more memory as they grow. `2**64 + 1` printed `18446744073709551617`.

**Rust** and **Zig** check by default in debug builds and let you choose the behavior explicitly. For `255 + 1` in an 8-bit unsigned variable, with the 1 only known at run time:

| | plain `+` | explicit wrapping | explicit check |
|---|---|---|---|
| **Rust, debug build** (`rustc`) | panics: `attempt to add with overflow` | `wrapping_add` → 0 | `checked_add` → `None` |
| **Rust, release build** (`rustc -O`) | wraps: 0 | `wrapping_add` → 0 | `checked_add` → `None` |
| **Zig, default (Debug) build** | panics: `integer overflow` | `+%` → 0 | |

All of these are choices layered over the same wrapping hardware: the machine just sets the carry and overflow flags (Chapter 5), and each language decides whether to look at them.

**OSE milestone:** none yet (ability scores are small numbers, 3 to 18, so they fit in a byte; we meet them in Chapter 4).
