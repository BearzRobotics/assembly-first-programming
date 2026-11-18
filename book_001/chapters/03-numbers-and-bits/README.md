# Chapter 3 — Numbers and Bits

**Prerequisites:** Chapter 2 (you can build a program and step through it in a debugger).

**By the end of this chapter you can:**
- Convert small numbers between binary, octal, hexadecimal, and decimal, and add and subtract in hex.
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

Add the place values that have a 1: 128 + 64 + 8 = **200**. So 200 is `11001000` in binary. In `llvm-mc` you write it with a `0b` prefix: `0b11001000`.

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

`llvm-mc`, LLDB, and GDB write hex with a `0x` prefix. A byte is always two hex digits, a 64-bit value sixteen.

### Octal: groups of three bits

**Octal** (base 8) uses the digits `0`–`7`, and **one octal digit is exactly three bits**. Group the bits in threes from the right:

```text
011 001 000   binary (padded on the left to a multiple of three)
  3   1   0   octal  →  0o310 = 3×64 + 1×8 + 0 = 200
```

Hex is the everyday choice because a byte is exactly two hex digits. Octal survives in one place you will meet constantly on Linux: **file permissions and flags**. `chmod 755` and the `O_CREAT` value in Appendix D are octal, because each permission set (read, write, execute) is three bits. `llvm-mc` (like C and the GNU assembler) writes octal with a **leading zero**: `0755`. That is a trap: `010` is *eight*, not ten, so never pad a decimal number with leading zeros. (NASM, by contrast, uses `0o755`, and `llvm-mc` rejects that form.)

### Converting between bases

Here are the first sixteen values in every base. Learn this table until you do not need to look at it; the hex column is the one that matters. (Appendix F has the full ASCII table in decimal, hex, and octal.)

| Decimal | Binary | Octal | Hex |
|---:|---|---|---|
|  0 | `0000` | 0 | 0 |
|  1 | `0001` | 1 | 1 |
|  2 | `0010` | 2 | 2 |
|  3 | `0011` | 3 | 3 |
|  4 | `0100` | 4 | 4 |
|  5 | `0101` | 5 | 5 |
|  6 | `0110` | 6 | 6 |
|  7 | `0111` | 7 | 7 |
|  8 | `1000` | 10 | 8 |
|  9 | `1001` | 11 | 9 |
| 10 | `1010` | 12 | A |
| 11 | `1011` | 13 | B |
| 12 | `1100` | 14 | C |
| 13 | `1101` | 15 | D |
| 14 | `1110` | 16 | E |
| 15 | `1111` | 17 | F |

Two formulas do all the work between decimal and any other base *b* (2, 8, or 16):

- **Base *b* → decimal: add up *digit × place value*.** For the digits *d₂ d₁ d₀*, the value is *d₂·b² + d₁·b + d₀*. The same sum is cheaper written as **Horner's rule**: start at 0 and, for each digit from the left, *multiply by b, then add the digit*. For `0x1ED`: (1 × 16 + 14) × 16 + 13 = 493. This is what a program does while it reads digits one at a time (Chapter 10).
- **Decimal → base *b*: divide repeatedly by *b*.** The **remainders, read from last to first,** are the digits (the example below).

Binary, octal, and hex are all powers of two (2, 2³, 2⁴), so between *those* three you never need decimal: **regroup the bits**.

| From → to | Method | Example, using 493 |
|---|---|---|
| decimal → binary, octal, hex | divide by 2, 8, or 16; remainders last-to-first | 493 ÷ 16 → `0x1ED` (below) |
| binary, octal, hex → decimal | Horner's rule: value = value × *b* + digit | `0755` = (7 × 8 + 5) × 8 + 5 = 493 |
| binary → hex | groups of **four** bits from the right, one hex digit each | `1 1110 1101` → `1`, `E`, `D` → `0x1ED` |
| hex → binary | each hex digit becomes four bits | `1`, `E`, `D` → `0001 1110 1101` |
| binary → octal | groups of **three** bits from the right | `111 101 101` → `7`, `5`, `5` → `0755` |
| octal → binary | each octal digit becomes three bits | `7`, `5`, `5` → `111 101 101` |
| octal → hex | octal → binary, regroup in fours | `755` → `111101101` → `0001 1110 1101` → `0x1ED` |
| hex → octal | hex → binary, regroup in threes | `1ED` → `000111101101` → `111 101 101` → `0755` |

(I checked the three spellings of 493 with `python3 -c 'print(bin(493), oct(493), hex(493))'`: `0b111101101 0o755 0x1ed`.) Chapter 10 §10.4 turns the two formulas into a program that converts decimal ↔ hexadecimal, and its challenge asks you to write the other conversions.

Worked example, decimal 493 to hex by repeated division by 16:

```text
493 ÷ 16 = 30  remainder 13  (D)    ← lowest digit
 30 ÷ 16 =  1  remainder 14  (E)
  1 ÷ 16 =  0  remainder  1  (1)    ← highest digit
read upward: 0x1ED        check: 1×256 + 14×16 + 13 = 493
```

The same 493 in octal, dividing by 8, is `0755`; `printf '%o %X\n' 493 493` prints `755 1ED` if you want to check. Your shell is a handy calculator: `echo $((16#1ED))` prints 493, and `printf '%X\n' 493` prints 1ED. In the debugger, `p/x 493`, `p/o 493`, `p/t 493`, and `p/d 0x1ED` do the same.

### Doing arithmetic in hex

Assembly programmers and debuggers read addresses, offsets, and register values in hex all day, so it pays to add and subtract in hex without converting to decimal. The rules are the decimal rules with 16 in place of 10: a column carries when it reaches 16, and borrows 16.

```text
   0x3A            0xC8              0x0F
 + 0x2B          - 0x5A            × 0x10
 ------          ------            ------
   0x65            0x6E              0xF0

A + B = 10 + 11 = 21 = 0x15: write 5, carry 1.   3 + 2 + carry 1 = 6.
```

Some shortcuts worth memorising:

- **Multiplying by 16 appends a zero**: `0x1ED × 0x10 = 0x1ED0`. Multiplying by 2 shifts the bits left by one.
- **All ones**: `0xFF` is 255, `0xFFF` is 4095, `0x1000 - 1 = 0xFFF`. The largest value of *n* hex digits is one less than `1` followed by *n* zeros.
- **Adding 1 to the top value overflows**: `0x7F + 1 = 0x80` (as bits, 127 becomes −128 when signed: §3.4), and `0xFF + 1 = 0x100`, which does not fit in a byte; the low byte becomes `0x00` and the carry flag is set (§3.5).
- **Negating** a value means "invert, then add 1", or equivalently subtract from `0x100` (for a byte): `0x100 - 0x5A = 0xA6`, so `0xA6` is −90 as a signed byte.
- **Sizes and addresses**: an address difference such as `0x40100e - 0x401007 = 7` tells you how many bytes the instruction at the lower address occupies (here the 7-byte `mov rbx, 3`). You did exactly this in Chapter 1's trace table.

> **Practice.** Do these by hand, then check with `printf '%X\n' $((0x...))`: `0x3A + 0x2B`, `0xC8 - 0x5A`, `0xFF + 0x01` (as a byte), `0x1000 - 0x1`, `0x7FFFFFFF + 1`. If you plan to debug a lot of assembly or read compiler output, this skill pays for itself quickly.

<!-- expect: printf '%X\n' 200 => C8 -->
<!-- expect: printf '%o\n' 200 => 310 -->
<!-- expect: bash -c 'echo $((2#11001000))' => 200 -->
<!-- expect: python3 -c 'print(f"{2**16-1:,}")' => 65,535 -->
<!-- expect: python3 -c 'print(f"{2**32-1:,}")' => 4,294,967,295 -->
<!-- expect: python3 -c 'print(f"{2**64-1:,}")' => 18,446,744,073,709,551,615 -->
<!-- expect: python3 -c 'print(bin(493), oct(493), hex(493))' => 0b111101101 0o755 0x1ed -->
<!-- expect: printf '%o %X\n' 493 493 => 755 1ED -->
<!-- expect: bash -c 'echo $((16#1ED))' => 493 -->
<!-- expect: printf '0x%X\n' $((0x3A + 0x2B)) => 0x65 -->
<!-- expect: printf '0x%X\n' $((0xC8 - 0x5A)) => 0x6E -->
<!-- expect: printf '0x%X\n' $((0x1ED * 0x10)) => 0x1ED0 -->
<!-- expect: printf '0x%X\n' $((0x100 - 0x5A)) => 0xA6 -->
<!-- expect: echo $((0x40100e - 0x401007)) => 7 -->
<!-- expect: printf 'Hi!\n' | xxd => 00000000: 4869 210a                                Hi!. -->
<!-- expect: bash -c "printf '\x01\x02\x03\x04' | xxd" => 00000000: 0102 0304                                .... -->
<!-- expect: make -s lldb.out; cat lldb.out => (unsigned long) 0b0000000000000000000000000000000000000000000000000000000011001000 -->
<!-- expect: make -s lldb.out; cat lldb.out => (unsigned long) 0b0000000000000000000000000000000000000000000000000000000001100100 -->
<!-- expect: make -s lldb.out; cat lldb.out => (unsigned char) 44 -->
<!-- expect: make -s lldb.out; cat lldb.out => rflags = 0x0000000000000203 -->
<!-- expect: make -s lldb.out; cat lldb.out => (unsigned long) 0xffffffffffffffff -->
<!-- expect: make -s lldb.out; cat lldb.out => (unsigned long) 18446744073709551615 -->
<!-- expect: make -s lldb.out; cat lldb.out => (unsigned long) -1 -->
<!-- expect: make -s lldb.out; cat lldb.out => (unsigned char) -128 -->
<!-- expect: make -s lldb.out; cat lldb.out => (unsigned char) 128 -->
<!-- expect: make -s lldb.out; cat lldb.out => 0x00402000: 0x78 0x56 0x34 0x12 -->
<!-- expect: make -s lldb.out; cat lldb.out => 0x00402000: 0x12345678 -->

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

> **Look it up.** [Intel SDM](https://cdrdv2.intel.com/v1/dl/getContent/671200) Vol. 1: §4.2.1 *Integers*, esp. §4.2.1.2 *Signed Integers* (two's complement); §3.4.3 *EFLAGS Register* (the carry flag); §1.3.1 *Bit and Byte Order* (endianness). Section numbers can shift between editions, so search by title. See [`reference/resources.md`](../../../reference/resources.md).

## 3.5 Overflow

If a result does not fit in the register width, the extra bits are **discarded**: the number *wraps around*. For 8 bits, 255 + 1 gives 0. There is no error. The CPU records that a carry happened in the **carry flag (CF)**, one bit of the flags register. Chapter 5 puts flags to work.

## 3.6 Observe: bits in registers and memory

> **Cheat sheet.** Appendix C §C.1 and §C.2 (register names and sizes; what a write does to the rest of a register) and Appendix E §E.2 (`p/x`, `p/t`, `x/NFU` in LLDB) and §E.1 (GDB).

File: [`bits.asm`](bits.asm). Build with `make`, then open it in LLDB with `lldb ./bits` and start it paused at its first instruction with `process launch --stop-at-entry` (Chapter 2 §2.8). Use `si` to step one instruction. We use LLDB's `p` (print) command with a format: `p/t` binary, `p/x` hex, `p/d` signed decimal, `p/u` unsigned decimal. (GDB users: the same `p/t`, `p/x`, `p/d`, `p/u` work, and `stepi` replaces `si`.)

> **Look it up.** LLDB's formats (`/t`, `/x`, `/d`, `/u`, `/c`) are listed under `help format` inside LLDB, and the [GDB-to-LLDB command map](https://lldb.llvm.org/use/map.html) shows `x` and `p`. GDB's own print formats are in [Output Formats](https://sourceware.org/gdb/current/onlinedocs/gdb.html/Output-Formats.html). Number syntax for the assembler (`0x12`, `0b1010`, `012` for octal): [Integers](https://sourceware.org/binutils/docs/as/Integers.html) in the GNU assembler manual, which `llvm-mc` follows.

### Registers have smaller names

`rax` is 64 bits wide. Its lower parts have their own names: `eax` (low 32 bits), `ax` (low 16), `al` (low 8). The same applies to `rbx` (`ebx`, `bx`, `bl`) and others. Chapter 4 lists them all.

### Overflow

After `si` twice (`mov rax, 200` and `mov rbx, 100`):

```console
(lldb) p/t $rax
(unsigned long) 0b0000000000000000000000000000000000000000000000000000000011001000
(lldb) p/t $rbx
(unsigned long) 0b0000000000000000000000000000000000000000000000000000000001100100
```

LLDB pads to the full 64 bits; the interesting part is the right-hand end, `11001000` (200) and `1100100` (100). Now step over `add al, bl`, an 8-bit addition of 200 + 100:

```console
(lldb) si
(lldb) p/d $al
(unsigned char) 44
(lldb) register read rflags
  rflags = 0x0000000000000203
```

300 needs nine bits (`1 0010 1100`). Only the low eight (`0010 1100` = 44) were kept. The flags register is shown as one number, `0x203`; write it in binary, `10 0000 0011`, and read the bits from the right: bit 0 is the **carry flag `CF`**, and it is 1, meaning a bit was lost. (Bit 1 is always 1, and bit 9 is `IF`, a flag the operating system controls; ignore both. GDB decodes the same register as `[ CF IF ]`.)

### Signed or unsigned: same bits

LLDB prints a register as unsigned unless you ask otherwise. After `mov rcx, -1`:

```console
(lldb) p/x $rcx
(unsigned long) 0xffffffffffffffff
(lldb) p/u $rcx
(unsigned long) 18446744073709551615
(lldb) p/d $rcx
(unsigned long) -1
```

`-1` is all 64 bits set: the same bits are `0xffffffffffffffff` in hex, 18446744073709551615 as an unsigned number, and −1 as a signed one. (LLDB's label `(unsigned long)` is the register's declared type; the number after it is what the format shows.) Likewise, after `mov sil, 0x80`:

```console
(lldb) p/d $sil
(unsigned char) -128
(lldb) p/u $sil
(unsigned char) 128
```

### Endianness: byte order in memory

`word32` holds the 32-bit value `0x12345678`. A 32-bit number needs four bytes, and there are two choices for their order. x86-64 uses **little-endian**: the *least significant byte goes at the lowest address*.

```console
(lldb) x/4xb &word32
0x00402000: 0x78 0x56 0x34 0x12
(lldb) x/xw &word32
0x00402000: 0x12345678
```

Read byte by byte, memory shows `78 56 34 12`, but when the CPU loads all four bytes into a register it reassembles them as `0x12345678`. You will see reversed bytes whenever you dump memory; do not be alarmed. (*Big-endian* machines, and network protocols, use the opposite order.)

### A file is just bytes

Everything in this chapter applies to files on disk too: a file is a row of bytes, and "text file" and "binary file" are names for how a program chooses to *read* them, not different kinds of storage. `xxd` shows a file as hexadecimal bytes beside their ASCII characters (`od -An -tx1` shows only the bytes):

```console
$ printf 'Hi!\n' > t.txt ; xxd t.txt
00000000: 4869 210a                                Hi!.
$ printf '\x01\x02\x03\x04' > b.bin ; xxd b.bin
00000000: 0102 0304                                ....
$ file t.txt b.bin
t.txt: ASCII text
b.bin: data
$ xxd -l 16 hello
00000000: 7f45 4c46 0201 0100 0000 0000 0000 0000  .ELF............
```

`Hi!` and a newline are the four bytes `48 69 21 0a` (Chapter 8's ASCII table); the second file's bytes are not letters, so the right-hand column shows dots and `file` can only call it `data`. Your own executable from Chapter 2 begins with the four bytes `7f 45 4c 46`, the "magic number" `0x7f` followed by the letters `E`, `L`, `F`, which is how the kernel and tools recognize an ELF file (Chapter 24). A program that reads a file must know which of these it has: nothing in the bytes says whether `78 56 34 12` is the number `0x12345678` (little-endian, as written by an x86 program) or `0x78563412` (big-endian, as many network formats are); the file's format description says so. I checked both readings of those four bytes in Python (`struct.unpack('<I', ...)` and `'>I'`). Chapter 21 designs a file format with exactly this in mind.

> **Look it up.** `man xxd`, `man od`, `man file`. Hex dumpers are the standard way to look at any file; Appendix E §E.7 lists them with the other inspection tools.

## 3.7 Guided exercises

1. Convert by hand, then check with `p/t` and `p/x` in the debugger (use `p/t 77`): 77 to binary, `0b10110110` to decimal, `0xFA` to decimal.
2. What are the signed and unsigned values of the 8-bit pattern `0xF0`? Work them out, then confirm using `mov sil, 0xF0` in a scratch program.
3. Change `word32` to `0xAABBCCDD` and predict the byte order `x/4xb` will print before running it.

## 3.8 Independent challenge

In a new program, store a 16-bit value with `.word 0x0102` and a 32-bit value with `.long 1` side by side. Predict the six bytes in memory, then check them with `x/6xb`. Explain each byte. Using only this chapter, no extra tools are needed.

## 3.9 Broken program

[`debugging/broken/03-average/`](../../debugging/broken/03-average/) should exit with 150, the average of 200 and 100. It does not. Use the debugger to find where the value goes wrong and write a root-cause explanation that mentions the width of the register and the carry flag.

## 3.10 Documentation exercise

Look up `p` formats in the debugger: from inside LLDB run `help format` and `help print`, or in GDB `help x` and `help print`, or read "Output Formats" in the GDB manual (`info gdb`, or sourceware.org/gdb/current/onlinedocs/gdb). Find the format letter that prints a value as a character, and use it on `0x48`.

## 3.11 Summary

- Bits have no inherent meaning; programs give them one.
- Hex is a compact way to write binary: one digit = four bits.
- Two's complement lets the same bits be read as signed or unsigned.
- Overflow wraps silently; the carry flag records it.
- x86-64 stores multi-byte numbers little-endian.

## 3.12 Transfer

*Checked:* the code and results below come from `ch03` files in [`reference/language-checks/`](../../../reference/language-checks/) (rerun with `make`); tested with GCC 15.2, rustc 1.99.1, Zig 0.17.0, Python 3.14.4.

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
