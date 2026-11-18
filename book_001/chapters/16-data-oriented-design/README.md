# Chapter 16 — Data-Oriented Design

**Prerequisites:** Chapters 7 (arrays), 9 (functions), 12 (records), 14 (dynamic memory), and 15 (data structures, especially §15.6, where you measured).

**By the end of this chapter you can:**
- Start a design from **what the program does with the data**, and say which fields each operation reads and writes.
- Explain what a **cache line** is, and show with a measurement that memory costs *lines touched*, not *bytes used*.
- Lay out the same characters as an **array of structures** (AoS) and as a **structure of arrays** (SoA), and say what each costs for a given job.
- Split a record into **hot** and **cold** parts.
- Process a whole column with **SSE2**, four or eight values per instruction, and explain why a structure of arrays makes that possible.
- Use an **index** as a character's identity, remove with **swap-remove**, and keep every column in step.
- Say when *not* to do any of this.

## 16.1 Ask what the program does with the data

Chapter 12 started with a question about *things*: what is a character? It has a name, hit points, a class, six ability scores, so we made a record with those fields and an array of records for the party. That is **object-oriented thinking**: find the things, give each thing its data, and write operations on one thing.

**Data-oriented design** asks a different question first: *what does the program do with all of this data, and which parts does each operation touch?* The two questions give different answers. Here is what the character manager does, written as operations on the *whole party*:

| Operation | Fields it reads or writes | How many characters |
|---|---|---|
| Add up everyone's experience | `xp` | all |
| Heal everyone by one hit point | `hp_cur`, `hp_max` | all |
| Find a character by name | `name_len`, `name` | all, until found |
| Show one character sheet | every field | one |
| Save the party to a file | every field | all |

The first two touch **two or three of the fifty-two bytes** of each record, over *every* record. Nothing about "a character is a thing with fields" tells you that is expensive. The machine does: it fetches memory in chunks, and a record array makes those chunks mostly full of bytes the operation does not want. This chapter measures how much that matters, then rearranges the data so the chunks are full of bytes it does.

Everything here is about **layout and access pattern**. The programs do exactly the same arithmetic as before; only where the bytes sit changes.

## 16.2 Memory is read in lines

A processor does not fetch one byte (or four) from memory. It fetches a whole **cache line**, which on every x86-64 processor you are likely to use is **64 bytes**, aligned to a multiple of 64, and keeps it in a small, fast **cache** near the core. The next read in the same line is almost free; a read in a different line has to fetch another one. You can ask your machine: `getconf LEVEL1_DCACHE_LINESIZE` printed `64` on mine, and so does `/sys/devices/system/cpu/cpu0/cache/index0/coherency_line_size`. The processor also notices when you are walking through memory in a regular pattern and fetches lines ahead of you (the **prefetcher**), which is why reading memory in order is so much faster than jumping around.

So the cost of reading is counted in **lines touched**, not in bytes used. [`stride.asm`](stride.asm) shows it. It reads a 64 MiB block of memory twenty times over, but only **one 4-byte value out of every S bytes**: `S = 4` reads every value, `S = 64` reads one value per cache line, `S = 256` skips three lines out of every four. Build them with `make`; each prints a checksum and the time of the twenty passes.

| S (bytes between reads) | reads per pass | lines touched per pass | time (best of five) |
|---|---|---|---|
| 4 | 16,777,216 | 1,048,576 (all) | 65 ms |
| 8 | 8,388,608 | 1,048,576 (all) | 34 ms |
| 16 | 4,194,304 | 1,048,576 (all) | 26 ms |
| 32 | 2,097,152 | 1,048,576 (all) | 24 ms |
| 64 | 1,048,576 | 1,048,576 (all) | 25 ms |
| 128 | 524,288 | 524,288 (half) | 40 ms |
| 256 | 262,144 | 262,144 (a quarter) | 18 ms |

(An AMD Ryzen 5 7600X; your numbers will differ, and they differ from run to run.) Look at the middle of the table. From `S = 16` to `S = 64` the program does **four times fewer reads** (4,194,304 down to 1,048,576), and the time does not move: 26, 24, 25 ms. The reads are not the cost. The cost is the **1,048,576 lines** that all three must pull in, and they pull in the same lines. At `S = 4` the loop is also busy doing sixteen million additions, so it is slower for a different reason (that is §16.5's subject). Past 64, fewer lines are touched and the time falls, but not smoothly: `S = 128` is slower than `S = 64` even though it touches half the lines. I did not investigate why (the processor's prefetcher is a likely suspect, and exercise 1 asks you to look further); the point of the table is the flat stretch, and it is a reminder that you measure, you do not assume.

> **Look it up.** `getconf -a | grep CACHE` and `lscpu` report the cache sizes on your machine; `man 3 sysconf` lists the `_SC_LEVEL1_DCACHE_LINESIZE` names. The processor manuals describe the same thing in detail: Intel's *Optimization Reference Manual* has a chapter on the memory hierarchy, and AMD's *Software Optimization Guide* for your processor family does the same. This book needs only one fact from them: **a line is 64 bytes, and a line is the unit of cost**.

## 16.3 An array of structures: what Chapter 12's record costs

The OSE character record is 52 bytes (§12.4). An array of them, **an array of structures (AoS)**, puts record 0 at offset 0, record 1 at offset 52, record 2 at offset 104. A cache line is 64 bytes, so a line holds a little more than one record, and records straddle line boundaries. Reading *one* 4-byte field, `xp`, from every record:

```text
byte:        0         52        104       156       208          (not to scale)
             [record 0][record 1][record 2][record 3][record 4]    52 bytes each; "xp" is the first 4 bytes of a record
cache lines: [ line 0   ][ line 1   ][ line 2   ][ line 3   ]...   64 bytes each, starting at 0, 64, 128, 192, ...
```

Every record contributes 4 useful bytes, and the processor fetches about one line (64 bytes) per record to get them: **4 of 64 bytes are useful, about 6%**. For a million characters, that is `1,000,000 × 52 / 64 = 812,500` lines, about 52 MB, to read 4 MB of numbers.

[`dod.asm`](dod.asm) builds a million characters four ways (it fills every layout from the same pseudo-random numbers, outside the timed part) and then runs one job on one layout. `MODE 0` totals `xp` over an array of the real 52-byte records, with `character.xp` and `character_size` from `character.inc`:

<!-- listing: dod.asm:135-139 -->
```gas
.Lloop:
    add   eax, [rdi + character.xp]         # one 4-byte field out of every 52 bytes
    add   rdi, character_size
    cmp   rdi, rsi
    jb    .Lloop
```

The loop is the one you wrote in Chapter 7, with the stride `character_size` instead of 4. Nothing is wrong with it. It is just spending 52 bytes of memory traffic per 4 useful ones. `make` builds `dod_0` through `dod_6`; each prints a checksum and the time of fifty passes over a million characters.

## 16.4 Hot and cold, and the structure of arrays

There are two ways to stop fetching bytes you do not use.

**Hot/cold splitting.** Some fields are used all the time (**hot**: `xp`, `hp_max`, `hp_cur`) and some almost never in bulk (**cold**: the name, the ability scores, the class). Keep the hot fields in a small record of their own, and the cold ones elsewhere, linked by the *same index*: character *i* is `hot[i]` and `cold[i]`. Our hot record is 8 bytes (`xp` 4, `hp_max` 2, `hp_cur` 2), which fits eight to a line. This is `MODE 1`.

**Structure of arrays (SoA).** Go all the way: one array per field. `xp_col[i]`, `hpmax_col[i]`, `hpcur_col[i]`, `level_col[i]`. A job that needs `xp` reads *only* `xp_col`, and every byte of every line is a byte it wants. This is `MODE 2`:

```text
array of structures (AoS), 52 bytes per character:
  [xp hpmax hpcur len name....... cls lvl scores pad][xp hpmax hpcur len name....... ...][ ...

structure of arrays (SoA), one array per field:
  xp_col:     [xp][xp][xp][xp][xp][xp][xp][xp] ...          4 bytes each, 16 to a line
  hpmax_col:  [hm][hm][hm][hm][hm][hm][hm][hm] ...          2 bytes each, 32 to a line
  hpcur_col:  [hc][hc][hc][hc][hc][hc][hc][hc] ...
  level_col:  [lv][lv][lv][lv][lv][lv][lv][lv] ...          1 byte each, 64 to a line
```

The change in the code is small. The address of field *f* of character *i* was `aos + i*52 + offset_f`; now it is `column_f + i*size_f`. The loop for `MODE 2`:

<!-- listing: dod.asm:151-155 -->
```gas
.Lloop:
    add   eax, [rdi]                        # every byte fetched is a byte we use
    add   rdi, 4
    cmp   rdi, rsi
    jb    .Lloop
```

Here are the three layouts on the same job (total `xp`, a million characters, fifty passes), best of five, with `make bench`:

| Mode | Layout | Bytes between one character's `xp` and the next | Time |
|---|---|---|---|
| 0 | array of 52-byte records | 52 | 37 ms |
| 1 | array of 8-byte hot records | 8 | 9 ms |
| 2 | array of `xp` values (SoA) | 4 | 9 ms |

(The same Ryzen 5 7600X. The AoS time moved between 37 and 58 ms in my repeated runs; the other two hardly moved.) Two things to notice.

First, **a four-fold difference from a change of layout alone**, with the same instructions in the loop. We estimated thirteen times fewer lines for SoA (812,500 against 62,500) and measured four times faster, not thirteen: processors prefetch well when you walk memory in order, which hides some of the cost. A prediction from line counts is a direction and a rough size, not a number. The result is checked, though: every mode prints the same checksum (511279849), and `make test` compares it with a Python model.

Second, **mode 1 is as fast as mode 2**, although it reads twice the bytes. By 8 bytes per character the loop is no longer waiting on memory; it is limited by how fast it can execute one `add`, one pointer increment, and one compare per character: fifty million character-visits in 9 ms is under a fifth of a nanosecond each, about one clock cycle per trip round the loop. Once memory is out of the way, the next bottleneck is the instruction count. That is §16.5.

**Does it depend on how many characters?** Yes. With `N` characters and `R` passes chosen so that `N × R` stays 50 million, the AoS pass took:

| N characters | AoS data size | AoS (mode 0) | SoA (mode 2) |
|---|---|---|---|
| 10,000 | 520 KB | 16 ms | 9 ms |
| 100,000 | 5.2 MB | 18 ms | 9 ms |
| 1,000,000 | 52 MB | 58 ms | 9 ms |
| 8,000,000 | 416 MB | 49 ms | 9 ms |

While the whole array fits in the processor's caches (the L2 cache of this core is 1 MiB, the shared L3 is 32 MiB) the cost of AoS is modest: 16 and 18 ms. When it no longer fits, it goes to 49 to 58 ms (these runs were noisier than the others). The SoA column does not change, because a column of 4-byte values is small enough to stay close. For a party of four characters none of this matters at all. §16.7 returns to that.

## 16.5 A column at a time: SSE2

A column of numbers is exactly what the processor's **vector** instructions want. Every x86-64 processor has sixteen 128-bit registers, `xmm0` to `xmm15`, and instructions that treat each as, say, four 32-bit numbers or eight 16-bit numbers and operate on **all of them at once**. These instructions are called **SSE2** (Streaming SIMD Extensions 2, where SIMD means "single instruction, multiple data"), and SSE2 is part of the x86-64 baseline, so you may use it on any machine this book targets.

The sum of a column, four values at a time (`MODE 3`):

<!-- listing: dod.asm:159-168 -->
```gas
    pxor  xmm1, xmm1                        # four running sums, one per 32-bit lane
.Lloop:
    movdqu xmm0, [rdi]                      # load four xp values (16 bytes)
    paddd xmm1, xmm0                        # add all four at once
    add   rdi, 16
    cmp   rdi, rsi
    jb    .Lloop
    pshufd xmm0, xmm1, 0x0E                 # fold the four sums into one: lanes 2,3 onto 0,1 ...
    paddd xmm1, xmm0
    pshufd xmm0, xmm1, 0x01                 # ... then lane 1 onto lane 0
```

`movdqu` loads 16 bytes from any address (the `u` is for *unaligned*), `paddd` adds four pairs of 32-bit numbers in one instruction (each lane wraps around on its own, with no carry between lanes), and the three folding instructions at the end add the four lane sums together: `pshufd` rearranges the lanes, with the pattern in its last operand. The loop runs a quarter as many times, and each time does the work of four.

> **Look it up.** [Intel SDM](https://cdrdv2.intel.com/v1/dl/getContent/671200) Vol. 2, *PADDB/PADDW/PADDD/PADDQ—Add Packed Integers*, *MOVDQU—Move Unaligned Packed Integer Values*, *PSHUFD—Shuffle Packed Doublewords*, *PXOR—Logical Exclusive OR*. The register view is in Vol. 1, chapter *Programming with Intel® Streaming SIMD Extensions 2 (Intel® SSE2)*.

The result: `MODE 3` took **2 ms** against `MODE 2`'s 9, and against 37 for the array of records. The whole chain: layout (37 to 9), then instructions (9 to 2).

A structure of arrays is what makes this possible. With 52-byte records the four `xp` values you want are 52 bytes apart, and no single load picks up four of them. With a column they are neighbours, and one 16-byte load takes four.

The same idea works for a job with a decision in it. **Heal** every character: if `hp_cur < hp_max`, add one to `hp_cur`. With records (`MODE 4`) that is a compare and a branch per character. With columns, `MODE 6` does **eight** characters in five instructions and **no branch**:

<!-- listing: dod.asm:210-219 -->
```gas
.Lloop:
    movdqu xmm0, [rdi]                      # eight hp_cur values
    movdqu xmm1, [rdx]                      # eight hp_max values
    pcmpgtw xmm1, xmm0                      # each lane: -1 (all ones) where hp_max > hp_cur, else 0
    psubw xmm0, xmm1                        # subtracting -1 adds 1; subtracting 0 changes nothing: no branch
    movdqu [rdi], xmm0
    add   rdi, 16
    add   rdx, 16
    cmp   rdi, rsi
    jb    .Lloop
```

`pcmpgtw` compares eight pairs of 16-bit numbers and writes, in each lane, either all one bits (that is `-1`, "true") or zero ("false"). Subtracting that from `hp_cur` adds one where the test was true and nothing elsewhere: the comparison became *data* instead of control flow, so there is nothing for the processor to mispredict (Chapter 5). Times, fifty passes over a million characters:

| Mode | Heal, stored as | Time |
|---|---|---|
| 4 | array of 52-byte records, compare and branch | 46 ms |
| 5 | two columns, compare and branch | 26 ms |
| 6 | two columns, eight at a time, no branch | 1 ms |

<!-- expect: (./dod_4; ./dod_5; ./dod_6) | grep -c 'checksum 23502052' => 3 -->
<!-- expect: ./dod_4 | head -1 => 23502052 -->(Every mode prints the same checksum, 23502052: the sum of everyone's `hp_cur` afterwards, checked against the Python model.) One millisecond is at the limit of what this clock call can resolve; read it as "roughly twenty-five times faster than mode 5", not as a precise ratio.

Three conditions hide in this code, and a comment or a test should hold each one:

- **N must be a multiple of 8** (4 for the sum). The loop works in whole groups and has no tail. `dod.asm` says so with `.error "N must be a multiple of 8"`. If you remove it and run `MODE 3` with `N=1000003`, the loop reads one value past the end of the array and the checksum still comes out right (511281622), but only because that value happens to be zero padding after the array. That is luck about where the assembler put things, not a property of the code. A real program finishes with a scalar loop for the leftover (exercise 3).
- **`pcmpgtw` compares signed numbers.** The kernel is right only while `hp_max` is below 32768. `columns.asm` allows hit points up to 65535, and does not use this kernel for that reason.
- **Sums wrap at 2³².** `xp` is kept below 1024 in `dod.asm` so a million characters cannot overflow; the number printed is the sum modulo 2³² regardless.

## 16.6 An index, not a pointer, and swap-remove

Chapter 15 (§15.4) taught you to keep an **index** to an element of a growable array, never an address. A structure of arrays pushes that rule all the way. A character is **not an object**; it is a number, *i*, and its data is `xp_col[i]`, `hpmax_col[i]`, `hpcur_col[i]`, `level_col[i]`. There is no single address to hold on to, so there is no way to hold a stale one.

[`columns.asm`](columns.asm) is a small command-line program (the same style as `ring.asm`) that keeps the OSE party this way:

<!-- run: printf 'a 100 8 5 1\na 250 12 12 2\na 7 9 3 3\nx 0\np\nh\nt\n' | ./columns -->
```console
$ printf 'a 100 8 5 1\na 250 12 12 2\na 7 9 3 3\nx 0\np\nh\nt\n' | ./columns
added as index 0
added as index 1
added as index 2
removed index 0
0: xp 7 hp 3/9 level 3
1: xp 250 hp 12/12 level 2
healed
total xp 257
```

Adding appends one value to each column. **Removal** is interesting. Chapter 15's `vec_remove` slides every later element down one place: it costs O(*n*) and *all* the indexes after the hole change. If the order does not matter, there is a much cheaper way, **swap-remove**: copy the **last** element into the hole and shrink the count by one. It is O(1), and only one character changes index (the last one, which is now called *i*). It is exactly what the `x` command does, in every column:

<!-- listing: columns.asm:97-119 -->
```gas
remove_character:
    mov   eax, [rip + count]
    cmp   edi, eax
    jae   .Lremove_character_none
    dec   eax                       # eax = the index of the last character
    mov   [rip + count], eax
    lea   r8, [rip + xp_col]
    mov   ecx, [r8 + rax*4]
    mov   [r8 + rdi*4], ecx
    lea   r8, [rip + hpmax_col]
    movzx ecx, word ptr [r8 + rax*2]
    mov   [r8 + rdi*2], cx
    lea   r8, [rip + hpcur_col]
    movzx ecx, word ptr [r8 + rax*2]
    mov   [r8 + rdi*2], cx
    lea   r8, [rip + level_col]
    movzx ecx, byte ptr [r8 + rax]
    mov   [r8 + rdi], cl
    mov   eax, 1
    ret
.Lremove_character_none:
    xor   eax, eax
    ret
```

This is the layout's price, and it is the real danger of columns: a character exists only because every column agrees. **Every operation that adds, removes, or moves a character must update every column.** Forget one and the characters scramble silently, because nothing in the program says "these four values belong together". The broken program of §16.11 does exactly that.

Two habits keep it safe. Every change to the set of characters lives in **one function** (`add_character`, `remove_character`), and no other code adds, removes, or moves a character. And the tests compare against a model that stores *whole* characters, as `model_columns.py` does (it uses a list of dictionaries, so it cannot have the bug).

Swap-remove also breaks something: **the order**. The party listing after `x 0` above is no longer in the order it was added. If order matters (an initiative order, a save file, a list that the user sees), slide instead, or keep a separate order. This is a decision, not a free speed-up.

> Swap-remove is so useful that the standard libraries of other languages name it: `Vec::swap_remove` in Rust, `ArrayList.swapRemove` and `MultiArrayList.swapRemove` in Zig (§16.14).

## 16.7 When not to

None of this is an argument for rewriting everything as columns. A short list of rules, in the order you should apply them:

1. **Measure first.** For a party of four characters, the layout is invisible. The AoS time at 10,000 characters was 16 ms *for fifty million character-visits*, about a third of a nanosecond each. Layout starts to matter when the data is large, the job runs over all of it, and the job runs often.
2. **Look at the dominant access.** An operation that needs *one whole character* (show a sheet, save one record, copy one) wants the fields next to each other: that is AoS, and a structure of arrays makes it do a gather from many arrays. Operations over *many characters, few fields* want columns.
3. **Fields that are used together stay together.** `hp_cur` and `hp_max` are read together by the heal job. If that is the only job that uses them, they can be one small record (hot/cold) instead of two columns. Splitting everything into separate columns is not the goal; splitting by *use* is.
4. **Keep the cold part out of the way, not out of the program.** The name and scores are still needed: the sheet, the save file, the search. A sensible design for the character manager is hot columns for bulk jobs and the full record kept for whole-character work, with one index linking them.
5. **Rebuilding is cheap; the order of the work is not.** Converting between layouts is a loop (the `build` routine of `dod.asm` is one), so you may keep records for the file format and columns in memory.

The OSE project takes the middle road of rule 4: **columns for the party in memory, whole records at the edges** (the sheet, the save file, the undo entries). §16.8 builds it. The program is still small enough that you will not feel the difference, which is itself the first rule; but the layout is the right one for the operations the program does in bulk. The full rewrite, with no record anywhere, is the challenge at the end of Chapter 26.

## 16.8 OSE milestone: the party as columns

Directory: [`projects/ose-character-manager/ch16-columns/`](../../projects/ose-character-manager/ch16-columns/), built on a new library file, [`lib/party.inc`](../../projects/ose-character-manager/lib/party.inc).

**The library.** A `party` is seven vecs in a row, one per field: `xp` (4 bytes per element), `hp_max` (2), `hp_cur` (2), `name` (33: the length byte and the 32 characters of Chapter 12, kept together so a pointer to an entry *is* a length-prefixed string), `class` (1), `level` (1), and `scores` (6). The 3 bytes of padding of the 52-byte record are simply not stored. One table (`party_layout`: for each column, where its field sits inside a record and how many bytes it is) drives every function, so the code is one loop over seven columns, not seven copies:

| Function | What it does |
|---|---|
| `party_get(party, i, record)` | **gather**: copy character *i*'s fields out of the columns into a record |
| `party_set(party, i, record)` | **scatter**: copy a record's fields into the columns, over character *i* |
| `party_push`, `party_insert`, `party_remove` | add at the end, add at *i*, remove *i* (sliding the rest down, so the order is kept): all seven columns, and if memory runs out half way the columns already changed are put back |
| `party_find_name(party, text, length)` | linear search reading **only** the name column (33 bytes per character instead of 52) |
| `party_total_xp`, `party_total_hp`, `party_total_max_hp` | one column each; the XP sum is the SSE2 loop of §16.5 with its scalar leftover loop |
| `party_heal_all`, `party_hurt_all` | the SSE2 kernels of §16.5: eight characters per instruction, no branch per character (heal), and `psubusw`, the *saturating* subtract that stops at zero (damage) |

Two details are worth reading in the source. The heal kernel flips the top bit of both columns (`pxor` with `0x8000`) before `pcmpgtw`, because `pcmpgtw` compares **signed** 16-bit numbers and hit points are unsigned up to 65535: the condition that §16.5 listed as a hidden assumption is removed here instead of documented. And `party_push` knows the rule of §16.6 in the form "all or nothing": a half-added character would leave the columns out of step.

**The program.** `character.asm` changes in seven places, and everything else is untouched: `party` is now `party_size` bytes (seven descriptors) and column 0 comes first, so `[party + vec.len]`, the number of characters, still means what it did. The search and the removal call `party_find_name` and `party_remove`; the add calls `party_push`; undo calls `party_insert`; the party list reads the **name and level columns directly** (it never needs the other fifty bytes); and the five actions that work on *one whole character* (show the sheet, edit a score, edit the name, roll, find by name) **gather** the current character into a working record, use the functions of Chapters 12 to 15 on it exactly as before, and, if they changed it, **scatter** it back (`load_current` and `store_current`). That is the hybrid: columns in memory for the work that spans the party, records at the edges for the work on one character.

**Behavior did not change.** This is checked, not assumed. The 25 session tests of Chapter 15 give the same output as before, except for the three new menu lines (I removed those lines from the new output and compared byte for byte), and the 8 random sessions against the Python model still pass. Then the stage adds three whole-party commands that use the columns:

<!-- run: printf 't\nd\nd\nt\nh\nt\nq\n' | ../../projects/ose-character-manager/ch16-columns/character | sed -n 's/^> //p' -->
```console
$ printf 't\nd\nd\nt\nh\nt\nq\n' | ./character | sed -n 's/^> //p'
Party totals - characters: 4, XP: 0, HP: 27/27
Everyone takes 1 damage (no one goes below 0).
Everyone takes 1 damage (no one goes below 0).
Party totals - characters: 4, XP: 0, HP: 19/27
The party rests: everyone with hit points below their maximum heals 1.
Party totals - characters: 4, XP: 0, HP: 23/27
Goodbye.
```

(`t` shows the totals, `d` hurts everyone by 1, `h` heals everyone by 1; the four characters have 8, 9, 4, and 6 hit points.)

**Tests.** `make test` runs 27 input/expected-output tests (the 25 of Chapter 15 and two new ones, `hurt-rest-totals` and `bulk-large-party`, whose totals I checked by hand), 8 random sessions, and `party_test`, which builds 19 characters with hit points up to 65535 (so the signed-compare trap and the leftover loops are both exercised) and checks the library against a Python model: 36 checks. The random sessions come from `fuzz_party.py`, extended with `h`, `d`, and `t`, and they grow the party past 8 characters, which is when the eight-at-a-time loops run; the model keeps a plain list of `[name, level, hp_cur, hp_max]`. As in §16.5's exercise and the Chapter 26 audit, I showed that the tests can fail: changing the heal's `psubw` to `paddw` makes the random sessions fail, and deleting the `pxor` that flips the sign bit makes `party_test` fail.

**The finished program.** Chapters 21 to 24 keep building on the record-based party of Chapter 15, so each of them changes one thing. In Chapter 26 the finished program takes the Chapter 16 layout: the loader parses a file into records (a file *is* a sequence of records) and `party_from_records` turns them into columns once the whole file is accepted; the saver gathers one character at a time; the debug build gains an invariant that all seven columns have the same length, with a test-only build that breaks it. Every one of its tests still passes. The question "should the whole program drop records entirely?" is the independent challenge of Chapter 26, with a worked solution.

**What it costs.** The party list is cheaper than before (two columns). Showing one sheet is a little dearer: seven `vec_get` calls and seven short copies instead of one address. And memory: each column is its own vec, and the book's allocator hands out a page per block, so four characters (196 bytes) occupy seven 4 KiB pages. The program is too small for either to be visible, but you can see the second with `tour/memmap.py` in Chapter 26 (a design that packs the columns into one block is one of that chapter's questions).

## 16.9 Guided exercises

1. **Predict, then run.** Without running anything, write down which of `stride_16`, `stride_32`, `stride_64` you expect to be fastest and why (§16.2). Run them. Then build one with `make WORK=8388608` (8 MiB, which fits in the L3 cache of most machines) and again with `make WORK=268435456` (256 MiB). Does the flat stretch of the table move? Try `stride_128` against `stride_64` a few times: is the slowdown repeatable?
2. **One more column.** Add a command `m` to `columns.asm` that prints the total current hit points. It is one pass over one column, like `t`, but `hp_cur` is 2 bytes wide: what does that change in the loop?
3. **The leftover.** In `dod.asm`, change `N` to 1000003 and delete the `.error` lines. Run `MODE 3`: is the checksum right? Why? Then write the loop properly: the SSE2 loop for the first `N` rounded down to a multiple of 4, and a scalar loop for the remaining one to three characters. Test with `N` = 1000001, 1000002, and 1000003 against `check_dod.py`'s model.
4. **Slide instead of swap.** In `columns.asm`, make `x` keep the order: move every later character down one place, in every column. How many loads and stores does removing index 0 cost with 64 characters in the party, against swap-remove? Which of §16.7's rules says when you would pay it?
5. **Seven pages.** `party_init` gives each of the party's seven columns its own vec, and the allocator hands each a whole page: four characters (196 bytes) use 28 KiB (Chapter 26 shows it with `tour/memmap.py`). Without writing code, describe a design in which the seven columns of a party share **one** allocation. What must happen when it grows, and what does each column's address become? What does `party_get` look like, and which functions of the library would change?

## 16.10 Independent challenge

**Poison, by list.** Add two commands to `columns.asm`: `s I` poisons character *I*, and `k` is one tick of poison, in which **every poisoned character loses one hit point** (never below zero) and the program prints how many were poisoned. The straightforward way is a `poisoned` byte in each character: `k` then visits every character and tests the flag. The data-oriented way is a **list of indexes** of the poisoned characters: `k` visits only those. Do it with the list. There is a catch, and it is the point of the exercise: removal moves the **last** character into the hole (§16.6), so *its index changes*, and the list of indexes must change with it. A poisoned character who is moved must stay poisoned, and a poisoned character who is removed must come off the list. Mark poisoned characters in the `p` listing. Test against a model that uses the plain flag (the design you are not using): it is the reference that cannot get the index wrong.

## 16.11 Broken program

[`debugging/broken/16-column-out-of-step/`](../../debugging/broken/16-column-out-of-step/) is `columns.asm` with one change. It builds and runs without complaint. Add three characters (`a 100 8 5 1`, `a 250 12 12 2`, `a 7 9 3 3`), remove the first (`x 0`), and print the party. One character shows the wrong hit points. Use the debugger to look at the columns before and after the removal, work out which one was not updated, and write the root-cause explanation. Do not look at the solution first; the clue is §16.6.

## 16.12 Documentation exercise

1. In the Intel SDM, read the entry for `PADDD`. What happens when the sum in one lane is too big for 32 bits: does a flag get set, does the result saturate, does the carry move into the next lane? How is that different from `PADDUSW`?
2. `PCMPGTW` and `PSUBW` made the heal job work. Find the entry for `PCMPEQW`. What does it write in a lane where the two values are equal? (Use the answer to write down how you would add 1 to `hp_cur` only for characters where `hp_cur` equals zero, "revive".)
3. `dod.asm` reads the clock with system call 228. Run `grep clock_gettime /usr/include/x86_64-linux-gnu/asm/unistd_64.h` to confirm the number, then read `man 2 clock_gettime`: what is the difference between `CLOCK_MONOTONIC` and `CLOCK_REALTIME`, and why is the first one the right choice for timing a loop?
4. `man 1 getconf` and `man 3 sysconf`: find the name of the setting for the L2 cache size, and print it on your machine.

## 16.13 Summary

- **Data-oriented design** starts from the operations on the data (which fields, how many records) and chooses the layout to suit them. It changes *where bytes are*, not what the program computes.
- Memory is fetched in **cache lines** of 64 bytes. Cost is counted in **lines touched**, not bytes used: reading one 4-byte field out of 52 pulls in about a line. (Measured with `stride.asm`: from stride 16 to stride 64 the time stayed flat while the number of reads fell four-fold.)
- An **array of structures** keeps a character's fields together (good for whole-character work). A **structure of arrays** keeps each field together (good for bulk work on a few fields). A **hot/cold split** is the middle: the fields used together in one small record.
- Total `xp` over a million characters: 37 ms from 52-byte records, 9 ms from a column, 2 ms with SSE2 (four additions per instruction). Heal: 46 ms, 26 ms, and 1 ms with SSE2 and no branch. Results depend on the machine and vary from run to run; the **ordering** is the finding.
- **SSE2** works on 128-bit `xmm` registers: `movdqu`, `paddd`, `pcmpgtw`, `psubw`, and `pshufd` handled four or eight numbers at a time. A comparison can produce a **mask** (all ones or all zeros) that you then use as arithmetic, instead of a branch.
- In a structure of arrays a character is an **index**. Add and remove must touch **every** column, from one function. **Swap-remove** (move the last into the hole) is O(1), but it changes the last element's index and does not keep the order.
- A trick has conditions (N a multiple of 8, signed compare, 32-bit wrap-around): write them down, or test them.
- Do not use any of this until you have measured, and not for operations that handle one whole character. The OSE party is the compromise: **columns in memory, records at the edges** (gather before, scatter after).

## 16.14 Transfer

*Checked:* the code and results below come from the `ch16` files in [`reference/language-checks/`](../../../reference/language-checks/) (rerun with `make ch16`); tested with GCC 15.2, rustc 1.98.1, Zig 0.17.1, Python 3.14.4, the C and Rust and Zig built with optimization on, and a million characters in each, fifty passes of the total. Timings are from a single run and vary from run to run; the ratios are what matter.

**Zig** is the language where this chapter is closest to the standard library. `std.MultiArrayList(Character)` is *a list of structs stored as a structure of arrays*: you append whole `Character` values and read them back whole (`list.get(i)`), but it keeps one array per field, and `list.items(.xp)` gives you the `xp` column as an ordinary slice. The structure I used has 52 bytes in an ordinary array, but its fields add up to 49: a `MultiArrayList` stores no padding between fields (the record's 3 padding bytes of §12.4 are not there). Total `xp`: 40 ms over `[]Character`, 9 ms over `list.items(.xp)`. It has `swapRemove` too: on `100, 250, 7`, `swapRemove(0)` left the `xp` column as `{ 7, 250 }`, the swap-remove of §16.6, performed on every column at once so they cannot get out of step. In other words: the Zig standard library built this chapter's structure, including its safety rule, into one type.

**C** has no such type, and you build columns by hand, as this chapter did. `sizeof(struct character)` is 52 as in assembly. The same total took 39 ms over the array of structs and **3 ms** over a `uint32_t` column, with `gcc -O2`. The compiler's output (`gcc -O2 -S -masm=intel`, Chapter 25) explains it: the column loop became a loop of `movdqu` and `paddd`, the SSE2 loop of §16.5, written by the compiler, while the loop over structs is the scalar `add ebx, DWORD PTR [rax]` and `add rax, 52` of §16.3. Built with `-O0` (no optimization), the two loops took 49 and 41 ms: the layout still mattered a little, but without optimization the loop's own instructions dominate, which is the lesson of §16.4's mode 1.

**Rust** gave the same picture. `size_of::<Character>()` is 52 with `#[repr(C)]` (the default representation may reorder fields; `repr(C)` keeps them in order). The total over a `Vec<Character>` took 50 ms; over a separate `Vec<u32>` it took **2 to 3 ms**. `Vec::swap_remove(0)` on `[100, 250, 7]` left `[7, 250]`, the last element in the hole.

**Python** shows the layout question in an interpreted language. An instance of a class with four `__slots__` is 64 bytes (and each field is a separate Python integer object); the standard library's `array.array("I")` stores the same numbers as a plain column of 4 bytes each. Total `xp`: 15 ms over a list of objects and 6 ms over the `array` column, with `sum()`. The gap is smaller than in the compiled languages because the interpreter does so much work per element that memory is not the bottleneck. (NumPy, which is not in the standard library, does for Python what the SSE2 loop did here.)

The pattern across languages: **the same data, laid out for the pass that runs most, is faster**, and compilers can go further (vectorize) when the layout allows. Languages differ in whether they give you the layout (Zig's `MultiArrayList`), the tools (C and Rust: you write the columns), or neither (Python: the interpreter, and a library if you want one). In assembly you choose the layout by writing it, which is the reason a book about assembly is a good place to understand why those other designs exist.

**OSE milestone:** the party is stored as columns (`lib/party.inc`, stage `ch16-columns`): the same 25 tests pass, three whole-party commands use SSE2 over the columns, and 36 checks pass. `columns.asm` is the small stand-alone model of the same idea with a swap-remove, and the broken pair `16-column-out-of-step` shows what happens when one column is left out.
