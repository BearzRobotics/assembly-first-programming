# Chapter 7 — Arrays and Memory Layout

**Prerequisites:** Chapter 6 (loops, `[label + rcx]` indexing previewed).

**By the end of this chapter you can:**
- Declare arrays of bytes, words, doublewords, and quadwords, and say where each element lives.
- Compute an element's address as *base + index × element size*.
- Use scaled addressing (`[base + index*4]`) and `lea`.
- Add a bounds check, and explain why the hardware will not.
- Use a lookup table indexed by a value (OSE: modifiers for all six ability scores).

## 7.1 What is an array?

An **array** is a row of elements of the *same size* stored one after another in memory. There is no gap, no label per element, and no record of how many there are. The program must know where the array starts and how big each element is.

```text
address:   0x402000   0x402001   0x402002        element size = 1 byte
          +----------+----------+----------+
bytes:    |    10    |    20    |    30    |
          +----------+----------+----------+
           [0]        [1]        [2]          index counts from 0
```

The element at **index** *i* lives at

> **address = base + i × element size**

where *base* is the address of element 0. That one formula is all arrays are. Indexes start at 0 because index 0 is *zero elements past the base*.

> **A thought to carry forward.** Most programs are loops over arrays, and a loop pays for the memory it walks past. Suppose you want the scores of three characters and also their hit points. You could keep *one* array holding score, hit points, score, hit points, ... or *two* arrays, one of scores and one of hit points. A loop that adds up the scores in the first layout steps past a hit-point value after every score; in the second layout it reads only scores, packed together. Neither is wrong yet, because three values cost nothing either way. But which one you pick is a decision about how the data is laid out, and Chapter 16 (Data-Oriented Design) shows that the decision can matter a thousandfold. For now, notice that you are making it: **a layout is a choice, not a fact.**

## 7.2 Declaring arrays

> **Look it up.** `.byte`, `.word`, `.long`, `.quad`: [Byte](https://sourceware.org/binutils/docs/as/Byte.html), [Word](https://sourceware.org/binutils/docs/as/Word.html), [Long](https://sourceware.org/binutils/docs/as/Long.html), [Quad](https://sourceware.org/binutils/docs/as/Quad.html). `.fill` (NASM's `times`): [Fill](https://sourceware.org/binutils/docs/as/Fill.html). `.` and arithmetic in constants: [Expressions](https://sourceware.org/binutils/docs/as/Expressions.html).

| Directive | Element size | Name |
|---|---|---|
| `.byte` | 1 byte | byte |
| `.word` | 2 bytes | word |
| `.long` | 4 bytes | doubleword |
| `.quad` | 8 bytes | quadword |

<!-- listing: arrays.asm:8-11 -->
```gas
bytes:  .byte 10, 20, 30                # 3 elements of 1 byte
words:  .word 1000, 2000, 3000          # 3 elements of 2 bytes
dwords: .long 100000, 200000, 300000    # 3 elements of 4 bytes
qwords: .quad 5000000000, 6000000000, 7000000000 # 3 elements of 8 bytes
```

`.fill N, 1, 0` repeats a byte *N* times, which is handy for tables. The assembler can count elements for you: after a `.long` array, `(. - dwords) / 4` is the number of 4-byte elements (`.` means "the current position"). Prefer that to a typed-in number, because a typed number goes stale when the array changes (Chapter 2's lesson, again).

## 7.3 Addressing with an index

> **Cheat sheet.** Appendix C §C.7 (operand sizes and memory operands) and Appendix B §B.2 (`lea`).

> **Look it up.** Intel SDM Vol. 1, §3.7.5 *Specifying an Offset* ([Intel SDM](https://cdrdv2.intel.com/v1/dl/getContent/671200)): displacement, base, index, and scale. Assembler syntax for it: [i386-Syntax](https://sourceware.org/binutils/docs/as/i386_002dSyntax.html).

Chapter 6 used `[scores + rcx]` for one-byte elements. For bigger elements, the CPU can **multiply the index for you**, by 1, 2, 4, or 8:

```gas
add   eax, [dwords + rcx*4]     # the 4-byte element at index rcx
add   rbx, [qwords + rcx*8]     # the 8-byte element at index rcx
```

The general form is `[base + index*scale + displacement]`, where any part may be left out. The scale must be 1, 2, 4, or 8; there is no `*3`. Both the base and index are 64-bit registers (so `rcx`, not `ecx`).

### `lea`: compute an address without reading memory

> **Look it up.** Intel SDM Vol. 2: [Intel SDM](https://cdrdv2.intel.com/v1/dl/getContent/671200) entry *LEA—Load Effective Address*.

`lea` ("load effective address") performs the address arithmetic of a memory operand but **does not read memory**. It stores the computed *address* in a register:

```gas
lea   r15, [names + r12*4]      # r15 = names + r12 * 4  (an address)
mov   eax, [names + r12*4]      # eax = the 4 bytes AT that address
```

Because it is just arithmetic, `lea` is also used for small multiplications: `lea r15, [r12 + r12*2]` computes `r12 × 3` (that is, `r12 + 2·r12`), which a scale cannot do. It changes no flags.

## 7.4 Observe: arrays of different sizes

File: [`arrays.asm`](arrays.asm). It sums a `dd` array and a `dq` array with scaled indexing:

<!-- listing: arrays.asm:19-24 -->
```gas
.L_start_next:
    add   eax, [dwords + rcx*4]         # scale 4: each element is 4 bytes
    add   rbx, [qwords + rcx*8]         # scale 8: each element is 8 bytes
    inc   ecx
    cmp   ecx, offset count
    jb    .L_start_next
```

Stop just before the exit (a breakpoint on the `mov edi, ecx` line, `breakpoint set -f arrays.asm -l 26`) and look:

<!-- expect: make -s lldb.out; cat lldb.out => (unsigned int) 600000 -->
<!-- expect: make -s lldb.out; cat lldb.out => (unsigned long) 18000000000 -->
<!-- expect: make -s lldb.out; cat lldb.out => 0x00402000: 0x0a 0x14 0x1e -->
<!-- expect: make -s lldb.out; cat lldb.out => 0x00402003: 1000 -->
<!-- expect: make -s lldb.out; cat lldb.out => 0x00402005: 2000 -->
<!-- expect: make -s lldb.out; cat lldb.out => 0x00402007: 3000 -->
<!-- expect: make -s lldb.out; cat lldb.out => 0x00402009: 100000 -->
<!-- expect: make -s lldb.out; cat lldb.out => 0x0040200d: 200000 -->
<!-- expect: make -s lldb.out; cat lldb.out => 0x00402011: 300000 -->
<!-- expect: make -s lldb.out; cat lldb.out => 0x00402015: 5000000000 -->
<!-- expect: make -s lldb.out; cat lldb.out => 0x0040201d: 6000000000 -->
<!-- expect: make -s lldb.out; cat lldb.out => 0x00402025: 7000000000 -->
```console
(lldb) p/d $eax
(unsigned int) 600000
(lldb) p/d $rbx
(unsigned long) 18000000000
(lldb) x/3xb &bytes
0x00402000: 0x0a 0x14 0x1e
(lldb) x/3dh &words
0x00402003: 1000
0x00402005: 2000
0x00402007: 3000
(lldb) x/3dw &dwords
0x00402009: 100000
0x0040200d: 200000
0x00402011: 300000
(lldb) x/3dg &qwords
0x00402015: 5000000000
0x0040201d: 6000000000
0x00402025: 7000000000
```

`x/3dw` means "3 values, decimal, **w**ord-sized (both debuggers call 4 bytes a word)"; `h` is 2 bytes, `g` ("giant") is 8. LLDB prints one element per line for sizes above one byte; GDB prints them in a row. (See LLDB's `help memory read` and GDB's [Examining Memory](https://sourceware.org/gdb/current/onlinedocs/gdb.html/Memory.html).) Check the formula: `qwords` is at `0x402015`; the third element is at `0x402015 + 2×8 = 0x402025`. ✔

**Notice the addresses.** `words` starts at `0x402003`, an odd address, because the assembler placed each array right after the previous one with no padding. The CPU can handle that, but it is better to keep data **aligned** (a 4-byte value at an address divisible by 4, and so on). Chapter 12 explains alignment, and the Intel manual defines it in Vol. 1, §4.1.1 *Alignment of Words, Doublewords, Quadwords, and Double Quadwords*.

## 7.5 Bounds: nothing checks for you

The hardware has no idea where an array ends. `[dwords + rcx*4]` happily reads whatever is at that address, whether it belongs to the array or not (you saw this in Chapter 2 and in Chapter 6's off-by-one). Checking is the program's job, and it costs a `cmp` and a jump.

A neat trick checks **both ends of a range with one unsigned comparison**. To test `3 ≤ score ≤ 18`, subtract the lower bound, then test unsigned:

```gas
sub   eax, 3            # eax = score - 3
cmp   eax, 18 - 3
ja    .L_bad_score      # unsigned "above"
```

If `score` was below 3, then `score - 3` is negative, which as an unsigned number is huge (Chapter 3), so `ja` catches it too.

## 7.6 OSE milestone: all six abilities

File: [`projects/ose-character-manager/ch07-abilities/abilities.asm`](../../projects/ose-character-manager/ch07-abilities/abilities.asm)

> **Simplified rule** (this book's own, not the OSE table): 3–8 → −1, 9–12 → 0, 13–18 → +1.

The program stores the six scores as a byte array, and uses a **lookup table** instead of the Chapter 5 chain of comparisons. The table holds one entry for each possible score, 3 through 18, saying which message to show:

```gas
scores: .byte 10, 12, 14, 9, 15, 11                     # STR INT WIS DEX CON CHA
names:  .ascii "STR "
        .ascii "INT "
        .ascii "WIS "
        .ascii "DEX "
        .ascii "CON "
        .ascii "CHA "                                         # 4 bytes each

modifier_index:
    .fill 6, 1, 0                           # scores 3..8   -> text 0
    .fill 4, 1, 1                           # scores 9..12  -> text 1
    .fill 6, 1, 2                           # scores 13..18 -> text 2
modifier_text: .ascii "-1"
               .ascii " 0"
               .ascii "+1"                  # 2 bytes each
```

For each ability the loop does: load the score, convert to a table index (`score - 3`), bounds-check, look up which text, and print `name`, `modifier `, `text`, newline:

```gas
    movzx eax, byte ptr [scores + r12]      # eax = scores[i]
    sub   eax, offset MIN_SCORE             # table index
    cmp   eax, MAX_SCORE - MIN_SCORE   # CHECK-EXPR
    ja    .L_bad_score                      # one unsigned compare checks both ends
    movzx r13d, byte ptr [modifier_index + rax] # 0, 1, or 2
    lea   r14, [modifier_text + r13*2]      # address of that 2-byte text
    lea   r15, [names + r12*4]              # address of this ability's name
```

<!-- run: make -s -C ../../projects/ose-character-manager/ch07-abilities >/dev/null && ../../projects/ose-character-manager/ch07-abilities/abilities -->
```console
$ make && ./abilities
STR modifier  0
INT modifier  0
WIS modifier +1
DEX modifier  0
CON modifier +1
CHA modifier  0
```

I tested the boundary scores too: with scores `3, 8, 9, 12, 13, 18` the output is `-1, -1, 0, 0, +1, +1`, and a score of 19 or 2 prints `Score out of range 3..18` and exits with status 1.

Two details worth noticing:

- **The loop counter is in `r12`, not `rcx`.** Every `syscall` destroys `rcx` (Chapter 6), and this loop makes several `write` calls each time round.
- **Index names.** The source defines `.equ ABIL_STR, 0`, `.equ ABIL_INT, 1`, and so on, so code can say *which* ability it means. They carry the `ABIL_` prefix on purpose: `str` and `int` are x86 *instruction names* (and NASM, which many readers know, refuses them as names with `comma, colon, decorator or end of line expected after operand`). I tested `llvm-mc` and it accepts `.equ STR, 0` and uses it correctly as a number, but a name that matches an instruction or register is still a trap for the next reader and for other assemblers, so the prefix stays.

## 7.7 Guided exercises

1. In `arrays.asm`, add a fourth element to **`dwords` only** (`400000`) and change `count` to 4. Predict `eax`, then predict `rbx`, then check both in the debugger. One of them is wrong. Which, and why? (Hint: what does the `qwords` loop read on its fourth pass?)
2. Fix exercise 1 properly: give each array its own length with `(. - label) / size` and a separate loop for each.
3. In the debugger, compute by hand the address of `qwords[2]` from `&qwords`, then confirm with `x/dg`.
4. In `abilities.asm`, change the names to three bytes with no padding (`"STR", "INT", …`). A scale of 3 does not exist, so compute `index × 3` with `lea`, and print the 3-byte name.
5. **Two arrays, one idea.** Declare two arrays of three `dword`s, `hp` (`8, 5, 11`) and `hp_max` (`8, 8, 11`), where element *i* of each describes character *i*. Write a loop that heals every character by 1 without going over its maximum, then a second loop that adds up the hit points. Notice which loop reads which array. (This is called *parallel arrays*: the same index means the same character in every array. Chapter 12 puts the fields in a record instead, and Chapter 16 explains when each is the better choice.)

## 7.8 Independent challenge

Make `abilities` print the six abilities in **reverse order** (CHA first). Count down with `dec`/`jnz`, and think about what `r12 - 1` means as an index.

## 7.9 Broken program

[`debugging/broken/07-forgot-base/`](../../debugging/broken/07-forgot-base/) prints `+1` for STR 10 and INT 12. Both should be `0`. Use the debugger to dump the lookup table (`x/16db &modifier_index`) and work out which entry the program is reading. Then find a score that makes the program read *outside* the table, and say what it prints.

## 7.10 Documentation exercise

Read Intel SDM Vol. 1, §3.7.5 *Specifying an Offset*. List the four components of an address computation, and the legal values of the scale factor. Then read the *LEA* entry in Vol. 2 and find what it says about the flags.

## 7.11 Summary

- An array is same-size elements back to back; element *i* is at *base + i × size*.
- `.byte/.word/.long/.quad` declare 1-, 2-, 4-, 8-byte elements; `.fill` repeats; `.` lets the assembler count.
- `[base + index*scale]` multiplies by 1, 2, 4, or 8 for free; `lea` computes an address without loading.
- Nothing stops you indexing past the end. Check bounds yourself, and use one unsigned compare for a two-sided range.
- A lookup table replaces a chain of comparisons with one memory read.

## 7.12 Transfer

*Checked:* the code and results below come from `ch07` files in [`reference/language-checks/`](../../../reference/language-checks/) (rerun with `make`); tested with GCC 15.2, rustc 1.99.1, Zig 0.17.0, Python 3.14.4.

**C.** `a[i]` is defined as `*(a + i)`: exactly *base + i × size*. For `int a[4] = {10, 20, 30, 40}` the program printed `a[2] = 30   *(a + 2) = 30   2[a] = 30` (the last form is legal C, because `*(2 + a)` is the same sum). Compiled at `-O2`, `return a[i]` for 4-byte ints is a single scaled load: `mov eax, DWORD PTR [rdi+rsi*4]`. C does not check bounds, so writing past the end of an array is the classic buffer overflow (Chapter 10).

**Checked languages** put the `cmp` and `ja` you wrote into the program for you. For a 3-element array indexed with 5 (a run-time value):

| Language | Result |
|---|---|
| **Rust** | `index out of bounds: the len is 3 but the index is 5` |
| **Python** | `IndexError: list index out of range` |
| **Zig** | `panic: index out of bounds: index 5, len 3` |

and Rust's compiled `a[i]` shows the check itself (`rustc -O`, Intel syntax):

```gas
get:    cmp   rdx, rsi                  # is i inside the length?
        jae   .Lget_LBB0_2              # no: jump to the panic code
        mov   eax, dword ptr [rdi + 4*rdx]
        ret
```

**Python lists** store *addresses* of their elements, not the values. `sys.getsizeof` grows by **8 bytes per element** whatever the element is: `[]` is 56 bytes, `[1]` is 64, `[1, 2]` is 72, a list holding one 1,000-character string is also 64, and a list of four different kinds of value (an int, a string, a float, `None`) is 88. So the elements need not be the same size.

**OSE milestone:** the six ability scores as an array, with modifiers through a lookup table.
