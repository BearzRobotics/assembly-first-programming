# Chapter 12 — Records and Structures

**Prerequisites:** Chapters 7 (arrays), 9 (functions and pointers), and 10 (the character manager so far).

**By the end of this chapter you can:**
- Describe a **record** (a "structure") by its fields, their **offsets**, and its **size**.
- Explain **alignment** and **padding**, predict a record's size by hand, and reorder fields to save space.
- Declare records as named field offsets (`.equ`), and fill instances field by field with `.fill` padding.
- Pass a record to a function **by pointer** and reach its fields with `[rdi + character.level]`.
- Walk an **array of records** with the right stride, and copy a record with `rep movsb`.
- Rebuild the OSE character manager around one `character` record.

## 12.1 Arrays hold one kind of thing. Records hold many.

An array (Chapter 7) is a row of elements that are all the same size, found by *index*. Real data is not like that. A character has a name, a level, six scores, hit points, and experience: different sizes and meanings, belonging together. A **record** (called a `struct` in C, a *structure* in many books) groups such **fields**, each found by *name*.

```text
 an ARRAY: same kind of thing, found by number          a RECORD: different things, found by name
 +----+----+----+----+----+----+                        +--------+------+------+------+---------+
 | 10 | 12 | 14 |  9 | 15 | 11 |  scores[0 .. 5]        |   xp   |hp_max|hp_cur| name | scores  |
 +----+----+----+----+----+----+                        +--------+------+------+------+---------+
   element i is at  base + i * size                        field f is at  base + offset of f
```

To the CPU a record is just bytes in memory, exactly like an array. What makes it a record is a **layout**: a table, agreed by every piece of code that touches it, saying *which byte offset holds which field* and *how many bytes the whole thing takes*. This chapter is about designing that table, getting the assembler to compute it for you, and using it.

> **A record is one choice, not the only one.** Chapter 7's exercise 5 kept `hp` and `hp_max` in two parallel arrays. A record keeps everything about *one* character together, which is convenient when you handle one character at a time (show it, edit it, save it). It is not convenient when you handle *one field of everybody*, such as "total the hit points," because you walk past every other field to get at the one you want. This book uses records here because most of the program handles one character at a time. Chapter 16 returns to the question, with measurements, and the project's party ends up storing its fields as columns and building records only when a whole character is needed. If you remember one thing from this chapter, make it that **offsets and sizes decide what the memory looks like**, and you are the one deciding.

## 12.2 Offsets, sizes, and alignment

The **offset** of a field is the number of bytes from the start of the record to the start of the field. The first field is at offset 0. Each next field starts where the previous one ends, **except** that the CPU and the ABI want most fields at an address that is a multiple of their own size. This is **natural alignment**:

| Field size | Should start at an offset that is a multiple of |
|---|---|
| 1 byte | 1 (anywhere) |
| 2 bytes | 2 |
| 4 bytes | 4 |
| 8 bytes | 8 |

**Why?** x86-64 does not forbid a misaligned access, but it costs extra, and some instructions refuse it:

> "Words, doublewords, and quadwords do not need to be aligned in memory on natural boundaries. … However, to improve the performance of programs, data structures (especially stacks) should be aligned on natural boundaries whenever possible. The reason for this is that the processor requires two memory accesses to make an unaligned memory access; aligned accesses require only one memory access." … "Some instructions that operate on double quadwords require memory operands to be aligned on a natural boundary. These instructions generate a general-protection exception (#GP) if an unaligned operand is specified."
> — Intel SDM Vol. 1, §4.1.1

```text
 byte:     0 1 2 3 | 4 5 6 7 | 8 9 ...        "|" marks a 4-byte boundary

 aligned:          [dword  ]                   a 4-byte value at 4 (bytes 4..7): ONE memory access
 unaligned:    [dword  ]                       a 4-byte value at 2 (bytes 2..5): crosses the
                                               boundary between byte 3 and 4: TWO accesses
```

> **Look it up.** [Intel SDM](https://cdrdv2.intel.com/v1/dl/getContent/671200) Vol. 1, §4.1.1 *Alignment of Words, Doublewords, Quadwords, and Double Quadwords*. The Linux ABI's rule for structures is in the [System V AMD64 psABI](https://gitlab.com/x86-psabi/x86-64-abi), §3.1.2 *Data Representation*, under *Aggregates and Unions*: "Each member is assigned to the lowest available offset with the appropriate alignment. The size of any object is always a multiple of the object's alignment." (Section numbers are from the version 1.0 draft.)

That last sentence explains the end of a record. An array of records puts each record right after the previous one, so each record must itself start aligned. The ABI therefore rounds a record's **total size** up to a multiple of its strictest field alignment, adding **padding** bytes at the end. The padding's contents are undefined (psABI, same section).

### Padding in pictures

Take four fields: two single bytes `a` and `c`, and two 4-byte numbers `b` and `d`. In the order *a, b, c, d* the 4-byte fields must jump to multiples of 4, and gaps (**padding**) appear:

```text
      0   1   2   3   4   5   6   7   8   9   10  11  12  13  14  15    <- offset of each byte
      +---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+
      | a |....pad....|  b (4 bytes)  | c |....pad....|  d (4 bytes)  |
      +---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+
```

16 bytes, but only 10 of them hold data. Put the **largest fields first** and the gaps nearly vanish:

```text
      0   1   2   3   4   5   6   7   8   9   10  11    <- offset of each byte
      +---+---+---+---+---+---+---+---+---+---+---+---+
      |  b (4 bytes)  |  d (4 bytes)  | a | c |..pad..|
      +---+---+---+---+---+---+---+---+---+---+---+---+
```

12 bytes for the same data: a 25% saving, and it only costs deciding the order. A good rule of thumb: **sort fields from largest to smallest.** (Often the order is constrained by other things: a file format, a hardware register layout, an ABI. Then you pay for the padding or declare the layout explicitly.)

I checked these sizes and offsets against two C compilers. In C the same two records are:

```c
struct careless { uint8_t a; uint32_t b; uint8_t c; uint32_t d; };   // sizeof = 16
struct tidy     { uint32_t b; uint32_t d; uint8_t a; uint8_t c; };   // sizeof = 12
```

GCC 15.2 and Clang 21.1 both report offsets `a@0 b@4 c@8 d@12`, size 16 for the first and `b@0 d@4 a@8 c@9`, size 12 for the second (using `offsetof` and `sizeof`; see `man 3 offsetof`, [offsetof(3)](https://man7.org/linux/man-pages/man3/offsetof.3.html)). The same System V rules produce the same numbers in assembly, as the next section shows.

## 12.3 Declaring records: named offsets

> **Cheat sheet.** Appendix B §B.8 (`.equ`, `.fill`, `.balign`, and the other directives) and §B.10 (NASM's `struc`, for readers who know it).

> **Look it up.** [Equ](https://sourceware.org/binutils/docs/as/Equ.html), [Fill](https://sourceware.org/binutils/docs/as/Fill.html), [Infix Operators](https://sourceware.org/binutils/docs/as/Infix-Ops.html) (`&`, `~`, `+`, `-` in constants). `llvm-mc` has no `struc` directive, so we build one from constants.

Counting offsets by hand is exactly the job a human should not do. Each field gets a constant whose value is its offset, written as *the previous field's offset plus the previous field's size*; the assembler computes every number. (NASM has a `struc` directive that does this bookkeeping; `llvm-mc` does not, but a chain of `.equ` lines is short and shows the arithmetic.) Where a 4-byte field must start at a multiple of 4, we round up with `(x + 3) & ~3`:

<!-- listing: layout.asm:10-15 -->
```gas
# layout of careless: each field is a constant holding its byte offset
.equ careless.a, 0
.equ careless.b, ((careless.a + 1) + 3) & ~3   # rounded up to a multiple of 4: a 4-byte field must start at a multiple of 4: skip to the next one
.equ careless.c, careless.b + 4
.equ careless.d, ((careless.c + 1) + 3) & ~3   # rounded up to a multiple of 4
.equ careless_size, careless.d + 4  # defines careless_size
```

`.equ` allocates nothing. It only defines **names for numbers**: `careless.a` is 0, `careless.b` is 4, `careless.c` is 8, `careless.d` is 12, and `careless_size` is 16. The expression `(x + 3) & ~3` clears the low two bits after adding 3, which rounds `x` up to the next multiple of 4 (`~3` is every bit set except the lowest two; Chapter 3's bit operations). File: [`layout.asm`](layout.asm) prints what the assembler computed:

<!-- run: ./layout -->
```console
$ make && ./layout
careless
  a         offset  0
  b         offset  4
  c         offset  8
  d         offset 12
  SIZE            = 16
tidy
  b         offset  0
  d         offset  4
  a         offset  8
  c         offset  9
  SIZE            = 12
character
  xp        offset  0
  hp_max    offset  4
  hp_cur    offset  6
  name_len  offset  8
  name      offset  9
  class_id  offset 41
  level     offset 42
  scores    offset 43
  SIZE            = 52
```

These are the same numbers GCC and Clang printed for the C versions. (For `character`, the C struct with the same field order also gives size 52.)

To *create* a record in memory, write the fields in order with ordinary data directives. Between fields, `.fill OFFSET - (. - 1b), 1, 0` writes as many zero bytes as it takes to reach the field's offset: `1:` is a label at the start of the record, `1b` means "the nearest label `1:` *b*ehind me" (`1f` would mean the next one *f*orward), and `. - 1b` is how many bytes have been written so far. Any field you do not mention is zero:

```gas
hero:
1:
    .fill character.hp_max - (. - 1b), 1, 0
    .word 8
    .fill character.name_len - (. - 1b), 1, 0
    .byte 19
    .fill character.name - (. - 1b), 1, 0
    .ascii "Brannoc Thistledown"
    .fill character.level - (. - 1b), 1, 0
    .byte 1
    .fill character.scores - (. - 1b), 1, 0
    .byte 10, 12, 14, 9, 15, 11
    .fill character_size - (. - 1b), 1, 0
```

## 12.4 The character record

The OSE character manager's record is defined in [`projects/ose-character-manager/lib/character.inc`](../../projects/ose-character-manager/lib/character.inc):

<!-- listing: ../../projects/ose-character-manager/lib/character.inc:26-35 -->
```gas
# layout of character: each field is a constant holding its byte offset
.equ character.xp, 0
.equ character.hp_max, character.xp + 4
.equ character.hp_cur, character.hp_max + 2
.equ character.name_len, character.hp_cur + 2
.equ character.name, character.name_len + 1
.equ character.class_id, character.name + NAME_MAX
.equ character.level, character.class_id + 1
.equ character.scores, character.level + 1
.equ character_size, ((character.scores + ABILITY_COUNT) + 3) & ~3   # rounded up to a multiple of 4
```

Here is its layout, 16 bytes per row. (`len` is `name_len`, `cls` is `class_id`, `lvl` is `level`; the dotted cells are padding.)

```text
      0   1   2   3   4   5   6   7   8   9   10  11  12  13  14  15    <- offset of each byte
      +---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+
      |       xp      | hp_max| hp_cur|len|      name (32 bytes)      |
      +---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+
      16  17  18  19  20  21  22  23  24  25  26  27  28  29  30  31    <- offset of each byte
      +---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+
      |                       ...name (32 bytes)                      |
      +---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+
      32  33  34  35  36  37  38  39  40  41  42  43  44  45  46  47    <- offset of each byte
      +---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+
      |         ...name (32 bytes)        |cls|lvl|       scores      |
      +---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+
      48  49  50  51    <- offset of each byte
      +---+---+---+---+
      |sco|....pad....|
      +---+---+---+---+
```

Design choices worth noticing:

- **Largest first.** `xp` (4 bytes) at 0, the two 2-byte hit-point fields at 4 and 6, then the single bytes. Every field is naturally aligned *without* any padding between fields.
- **Padding at the end.** The fields end at byte 49. The record is 52 bytes: 3 bytes of padding to reach a multiple of 4, so that records in an array stay aligned. (A name capacity of 31 instead of 32 would make the record exactly 48, with no padding at all. That is a design decision, and a small one.)
- **`name_len` and `name` stay together.** `write_p` (Chapter 9) wants the address of a length byte immediately followed by the text. Keep those two fields adjacent, and a pointer to `name_len` *is* a length-prefixed string.
- **A class is a number.** `class_id` is one byte. The text lives in a table.

### The record in memory

This is the actual 52 bytes of `hero`, copied out of the running program with the debugger (`x/52xb &hero`, which both LLDB and GDB understand) and drawn into the boxes:

```text
      0   1   2   3   4   5   6   7   8   9   10  11  12  13  14  15    <- offset of each byte
      +---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+
      |       xp      | hp_max| hp_cur|len|      name (32 bytes)      |
      | 00| 00| 00| 00| 08| 00| 08| 00| 13| 42| 72| 61| 6e| 6e| 6f| 63|
      +---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+
      16  17  18  19  20  21  22  23  24  25  26  27  28  29  30  31    <- offset of each byte
      +---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+
      |                       ...name (32 bytes)                      |
      | 20| 54| 68| 69| 73| 74| 6c| 65| 64| 6f| 77| 6e| 00| 00| 00| 00|
      +---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+
      32  33  34  35  36  37  38  39  40  41  42  43  44  45  46  47    <- offset of each byte
      +---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+
      |         ...name (32 bytes)        |cls|lvl|       scores      |
      | 00| 00| 00| 00| 00| 00| 00| 00| 00| 00| 01| 0a| 0c| 0e| 09| 0f|
      +---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+
      48  49  50  51    <- offset of each byte
      +---+---+---+---+
      |sco|....pad....|
      | 0b| 00| 00| 00|
      +---+---+---+---+
```

Read it field by field:

- `xp` is `00 00 00 00`, zero.
- `hp_max` is `08 00`. Two bytes, and the 8 comes first: **little-endian** (Chapter 3), exactly like the `0x12345678` stored as `78 56 34 12`.
- `len` is `13` hex = 19, and the next 19 bytes `42 72 61 … 6e` are "Brannoc Thistledown" in ASCII (Chapter 8). The other 13 bytes of the 32-byte name field are zeros, because the `.fill` lines write zeros for what the name does not use.
- `cls` is `00` (the first class, Fighter) and `lvl` is `01`.
- The six scores are `0a 0c 0e 09 0f 0b` = 10, 12, 14, 9, 15, 11. The last one wraps to the final row.
- The last three bytes `00 00 00` are the padding.

### Class names: an array of pointers

`class_id` selects a name from a table of **pointers**: each entry is the 8-byte address of a zero-terminated string:

```text
 class_names (4 entries x 8 bytes)            the strings
 +----------------+
 | 0: address   --+------------------------>  "Fighter", 0
 +----------------+
 | 1: address   --+------------------------>  "Cleric", 0
 +----------------+
 | 2: address   --+------------------------>  "Magic-User", 0
 +----------------+
 | 3: address   --+------------------------>  "Thief", 0
 +----------------+
 mov rdi, [class_names + rax*8]      ; rax = class_id: load the pointer, then print the string
```

An 8-byte element, so the scale is 8, the largest allowed (Chapter 7). This is an *array of pointers to strings*, the same shape as the `argv` array that Linux hands every program.

## 12.5 Using a record through a pointer

A function that works on a character receives **the address of the record** in `rdi`: one 8-byte register, no matter how big the record is. That is **passing by pointer**. (Passing the record *by value* would mean copying all 52 bytes.) The function reaches a field by adding that field's offset:

```text
         rdi holds the ADDRESS of the record (call it A)
          |
          v
 A + 0    +-------------------------------------+
          | xp         4 bytes                  |
 A + 4    | hp_max     2                        |
 A + 6    | hp_cur     2                        |
 A + 8    | name_len   1                        |
 A + 9    | name       32                       |
 A + 41   | class_id   1                        |
 A + 42   | level      1   <---  mov al, [rdi + character.level]      reads the byte at A + 42
 A + 43   | scores     6                        |
 A + 49   | (padding)  3                        |
          +-------------------------------------+
 A + 52     the next record would start here
```

```gas
movzx eax, byte ptr [rdi + character.level]   # 1 byte
movzx eax, word ptr [rdi + character.hp_cur]  # 2 bytes ("word")
mov   eax, [rdi + character.xp]               # 4 bytes (the register name eax gives the size)
```

The size of each access comes from the *field*: the layout says `hp_cur` is 2 bytes, so the code reads a `word`. Reading it with the wrong size is a silent bug: the assembler does not know what the field is *supposed* to be.

Because a function may call others that change caller-saved registers, a function that keeps the pointer across calls puts it in a callee-saved register (`r14` in `show_sheet`). That is Chapter 9's rule; the only new thing is that the value happens to be a pointer.

### Copying a record

> **Cheat sheet.** Appendix B §B.6 (`rep movsb`, `rep stosb`).

To copy one whole record to another, use the string-move instruction with a repeat prefix:

```text
          rsi (source)                         rdi (destination)
            |                                     |
            v                                     v
   src:  [ 52 bytes of a record ]   ---->   dst: [ 52 bytes: becomes a copy ]

   mov ecx, character_size
   rep movsb          ; repeat ecx times:  copy the byte at [rsi] to [rdi], then rsi += 1, rdi += 1
```

```gas
character_copy:                     # (rdi = destination, rsi = source)
    mov   ecx, offset character_size
    rep movsb
    ret
```

> **Look it up.** [Intel SDM](https://cdrdv2.intel.com/v1/dl/getContent/671200) Vol. 2: *MOVS/MOVSB/MOVSW/MOVSD/MOVSQ—Move Data From String to String* and *REP—Repeat String Operation (Prefix)*. `rep movsb` copies `rcx` bytes forward from `[rsi]` to `[rdi]` and moves both pointers; it assumes the *direction flag* is clear, which the System V ABI guarantees at function entry (psABI §3.2.1: "The direction flag DF in the %rFLAGS register must be clear … on function entry and return").

## 12.6 An array of records

A record is a *single* object. Several records one after another form an array, and the formula from Chapter 7 still holds, with the record size as the element size:

```text
 party               party + 52          party + 104         party + 156
   |                     |                   |                   |
   v                     v                   v                   v
   +---------------------+-------------------+-------------------+
   |      record 0       |      record 1     |      record 2     |
   |      52 bytes       |      52 bytes     |      52 bytes     |
   +---------------------+-------------------+-------------------+

   record i is at  party + i * character_size
```

The scale in an address can only be 1, 2, 4, or 8, so a 52-byte stride cannot be written as `[party + rcx*52]`. Either multiply once, `imul rdx, rcx, character_size`, and then use `[party + rdx + character.level]`, or keep a *running pointer* and add `character_size` each time round.

**Use `character_size`, not a number.** The record is 52 bytes, not 49 (the sum of the field sizes), because of the padding at the end. The broken program for this chapter steps by 49, and every record after the first is read from the wrong place. See §12.9.

## 12.7 OSE milestone: the character manager, built on a record

File: [`projects/ose-character-manager/ch12-records/character.asm`](../../projects/ose-character-manager/ch12-records/character.asm)

Until now the character's data were loose variables: `name`, `level`, `scores`, … The program is now built around one `character` record, `hero`, and every function that touches a character takes a pointer to it:

| Function | Receives |
|---|---|
| `show_sheet` | `rdi` = pointer to a character |
| `edit_score` | `rdi` = pointer to a character |
| `edit_name` | `rdi` = pointer to a character |
| `roll_scores` | `rdi` = pointer to a character |

Why? The next chapters keep *several* characters (search, sort, a collection, a file). A function that takes a pointer works on any of them. A function that uses the global variable `level` works on one forever.

### A refactor must not change behavior

This is a **refactor**: restructure the code without changing what it does. The best proof is the existing test suite. The program has 12 saved test scripts and a dice sanity check from Chapters 10 and 11 (`make test`). I ran them against the refactored program, **unchanged**, and all 12 passed, and the 1,800 dice rolls gave the same mean (10.493). The structure changed; the behavior did not.

### Then add something, and see only that change

With the data in a record, a new feature is cheap. The record already holds `hp_max`, `hp_cur`, and `xp`, so the sheet now shows them:

<!-- expect: printf '1\nq\n' | ../../projects/ose-character-manager/ch12-records/character => HP: 8/8   XP: 0 -->
<!-- expect: printf '1\nq\n' | ../../projects/ose-character-manager/ch12-records/character => WIS 14  (mod +1) -->
```console
$ printf '1\nq\n' | ./character
...
=== Character Sheet ===
Name:  Brannoc Thistledown
Class: Fighter    Level: 1
HP: 8/8   XP: 0
-----------------------
STR 10  (mod  0)
INT 12  (mod  0)
WIS 14  (mod +1)
DEX  9  (mod  0)
CON 15  (mod +1)
CHA 11  (mod  0)
```

That was the *only* change to the output. I regenerated the expected output of the tests and compared old to new: the entire difference was one added line, `HP: 8/8   XP: 0`, once per sheet in <!-- expect: ls ../../projects/ose-character-manager/ch12-records/tests/*.in | wc -l => 12 -->each of the 12 tests, with nothing removed. (Reviewing that kind of diff, instead of accepting new expected output blindly, is the point of having tests.)

## 12.8 Guided exercises

1. Work out by hand the offsets and size of `{ u8 a; u16 b; u8 c; u32 d; u8 e }`. Then reorder the fields to make it smaller and recompute. Check your answers by declaring both with `.equ` chains, and by compiling the equivalent C with `gcc` and printing `sizeof` and `offsetof`.
2. **Add a field.** Insert `.gold: resd 1` right after `.xp` in `character.inc`. *Do not change any other file.* Rebuild and run `make test`. What is `character_size` now? What does this tell you about hard-coded numbers?
3. Write `character_copy(rdi = destination, rsi = source)` with `rep movsb`. Copy a record, change the copy's level, and show that the original is unchanged and the name came along.
4. Add a menu option **6) Choose the class** that asks for 1 to 4 and stores `class_id` (remember the stored value is 0 to 3). Show the class on the sheet.
5. **Same data, two layouts.** Declare three characters twice: once as an array of three `character` records, and once as parallel arrays of their `hp` values. Write a function that totals hit points for each layout. In the debugger, count how many *different 64-byte-aligned addresses* each loop reads (an address divided by 64, rounded down). You are not measuring speed yet. You are counting what Chapter 16 will say matters.

## 12.9 Independent challenge

Write `party_total_level(rdi = address of the first record, esi = count) -> eax`, the sum of the levels of `count` consecutive records. You cannot use `*52` as a scale, so decide how to step. Test it on an array of three records with levels 1, 2, and 3.

## 12.10 Broken program

[`debugging/broken/12-wrong-stride/`](../../debugging/broken/12-wrong-stride/) prints the name and level of three characters, but only the first is right. The code steps from one record to the next by adding 49, "the sum of the field sizes". Find, with the debugger, where the second record *really* starts (hint: GDB's `find &party, +200, "Bo"`, or LLDB's `memory find -s "Bo" -c 1 -- &party (&party+200)`), and explain the difference in terms of padding.

## 12.11 Documentation exercise

1. In the psABI §3.1.2, find the rule for a structure's size and alignment, and apply it to `character`: what is its alignment, and why is its size 52 and not 49?
2. In Intel SDM Vol. 1 §4.1.1, find which kind of instruction faults on unaligned memory operands. What would that mean for an array of 52-byte records if one of those instructions were used on a field?
3. Read about `rep movsb` in the SDM. What does it do to `rcx`, `rsi`, and `rdi`? What flag decides whether the pointers move forward or backward?

## 12.12 Summary

- A record is bytes plus an agreed **layout**: field offsets and total size.
- Fields should sit at offsets that are multiples of their own size (natural alignment). The ABI pads to make that so, and pads the end so arrays of records stay aligned. **Sort fields largest first** to waste less.
- A chain of `.equ` lines gives names to the offsets and size, ordinary data directives with `.fill` padding create an instance, and the assembler does the arithmetic, so the layout can change without touching the code.
- Pass a record by **pointer**; reach a field with `[rdi + record.field]`, using the field's size for the access.
- In an array of records the stride is the record's **size** (with padding), not the sum of its fields. Use `record_size`.
- A refactor should leave the existing tests passing, unchanged.

## 12.13 Transfer

*Checked:* the code and results below come from `ch12` files in [`reference/language-checks/`](../../../reference/language-checks/) (rerun with `make`); tested with GCC 15.2, rustc 1.99.1, Zig 0.17.0, Python 3.14.4.

This is exactly C's `struct`: `s.level` compiles to `[ptr + offset]`, `sizeof(struct character)` is `character_size`, and `offsetof` gives the numbers the `.equ` chain computes. C keeps fields in the order you wrote them (16 bytes for the careless record, 12 for the tidy one, 52 for `character`, as GCC and Clang reported).

**Rust and Zig reorder by default, and give you the C layout on request.** For the careless record `{ a: u8, b: u32, c: u8, d: u32 }`:

| | default layout | C layout |
|---|---|---|
| **Rust** | `struct`: size **12** (the compiler sorted the fields) | `#[repr(C)] struct`: size **16**, offsets `a=0 b=4 c=8 d=12` |
| **Zig** | `struct`: size **12** | `extern struct`: size **16**, offsets `a=0 b=4 c=8 d=12` |

And the book's `character` record, declared as a `#[repr(C)] struct` in Rust and an `extern struct` in Zig, has **size 52 and exactly the offsets of the `.equ` chain**: `xp=0 hp_max=4 hp_cur=6 name_len=8 name=9 class_id=41 level=42 scores=43`. The Rust Reference describes why: the default layout guarantees only that "the offset of a field is divisible by that field's alignment" and that fields do not overlap, and says the ordering "does not have to be the same as the order in which the fields are specified in the declaration" ([Type layout](https://doc.rust-lang.org/reference/type-layout.html)). Use the C layout whenever a record is shared with C code (Chapter 25) or written to a file (Chapter 21).

**Python** objects are different: an instance keeps its fields in a dictionary and finds them **by name at run time**. For an object with `xp`, `level`, and `name`, `c.__dict__` printed `{'xp': 0, 'level': 1, 'name': 'Brannoc'}`, and `c.__dict__["level"]` looked `level` up by its name, where assembly (and C) use a fixed offset. That flexibility has a price in memory and time.

**OSE milestone:** the character manager is built on a `character` record; all functions take a pointer; the existing tests pass unchanged, and the sheet gains an HP/XP line.
