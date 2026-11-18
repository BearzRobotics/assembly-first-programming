# Exercise solutions (SPOILERS)

Try the exercises first. Every file here was assembled with `llvm-mc`, linked with `ld`, and run; the verified results are below. Build one with, for example:

```console
$ llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g ex2-exit-42.asm -o ex.o && ld -o ex ex.o && ./ex; echo $?
```

| Exercise | Result |
|---|---|
| ch02 ex1 | Longer message prints fully; nothing else changes because `length` is computed by `equ $ - message`. |
| ch02 ex2 | exit status 42 |
| ch02 ex3 | segfault, exit 139; see Chapter 2 §2.5 hint |
| ch02 challenge | prints `Hello` then `World` |
| ch03 ex1 | 77 = `1001101`; `0b10110110` = 182; `0xFA` = 250 |
| ch03 ex2 | `0xF0` is 240 unsigned, −16 signed |
| ch03 ex3 / challenge | `0xAABBCCDD` → `dd cc bb aa`; `dw 0x0102` + `dd 1` → `02 01 01 00 00 00` |
| ch03 doc | `p/c 0x48` prints `72 'H'` |
| ch04 ex1 | scores 12,13,14,15,12,12 → average 13, remainder 0 |
| ch04 ex2 | changing the first `add` to `sub` gives total 47, exit status 7 |
| ch04 ex3 | exit status 20 |
| ch04 ex4 | `mov eax, 5` → `rax = 0x5`; `mov ax, 5` → `rbx = 0xffffffffffff0005` |
| ch04 challenge | exit status 5, equal to the remainder `div` leaves in `edx` |
| ch05 ex1 | 3, 8 → `-1`; 9, 12 → `0`; 13, 18 → `+1` |
| ch05 ex2 | with `eax = 5`, exit status 3: both tests say "greater" |
| ch05 ex3 | with `esi = 8`, exit status 0: `test esi, 1` gives zero, so `ZF` is set and `jz` is taken |
| ch05 challenge | five tiers; verified 3, 5 → −2; 6, 8 → −1; 9, 12 → 0; 13, 15 → +1; 16, 18 → +2 |
| ch06 ex1 | first three scores → exit 36 |
| ch06 ex2 | count-down loop → exit 71 |
| ch06 ex3 | `.discard` runs **2** times for the line `ab`: `b`, then the newline, are discarded (`a` is the choice). Verified in GDB: with input `ab`, `q` the breakpoint is hit 3 times in total, because the `q` line's newline adds one more pass. |
| ch06 challenge 1 | highest score → exit 15 |
| ch06 challenge 2 | option `3` prints the total; `Q` quits (verified with piped input) |
| ch07 ex1 | `eax` = 1000000 (correct), but `rbx` = 26589934636 instead of 18000000000: the qword loop's fourth pass reads 8 bytes *past the end of `qwords`* and adds them (here `0x20000002c`). The value depends on the file layout, so yours may differ; the point is that nothing stops the read. |
| ch07 ex2 | with separate lengths and four elements each: `eax` = 1000000, `rbx` = 26000000000 |
| ch07 ex3 | `&qwords` = `0x402015` in our build; `+16` = `0x402025` holds 7000000000 |
| ch07 ex4 | `lea r15,[r12+r12*2]` then `lea r15,[names+r15]`; prints the same six lines |
| ch07 ex5 | [`ex5-parallel-arrays.asm`](ch07/ex5-parallel-arrays.asm): `hp` 8, 5, 11 with maxima 8, 8, 11 heal to 8, 6, 11; the total, 25, is the exit status. Loop 1 reads both arrays; loop 2 reads only `hp`. |
| ch07 challenge | reverse order: `CHA CON DEX WIS INT STR` |
| ch08 ex1 | lowercase: `sub edx,'A'` / `cmp edx,'Z'-'A'` / `add eax,32`; prints `brannoc thistledown, level 1` |
| ch08 ex2 | without the 0, the first scan runs on: it prints `Brannoc`, the BEL byte (the length prefix 7), `Brannoc` (the second string), a newline (the byte of `newline`), and a stray `,` that follows the data in our build, then stops at the next 0 byte. Then the program's own newline and the correctly measured second string follow. The stray bytes depend on the file layout. |
| ch08 ex3 | `"日本語"`: 3 characters (exit status 3), 9 bytes (`p $ebx`) |
| ch08 ex4 | `'}'` = 125 (0x7D), space = 32 (0x20), newline = 10 (0x0A); verified with `p/d` and `p/x` in GDB |
| ch08 ex5 | hex output for `0, 255, 4096, 4294967295` is `0 FF 1000 FFFFFFFF` |
| ch08 challenge | signed output for `0, 7, -42, 1234567, -2147483648, 2147483647` is correct. `-2147483648` works because `neg` leaves `0x80000000`, which as an unsigned number is 2147483648. |
| ch09 ex1 | `push` lowers `rsp` by 8, `pop` raises it by 8; `call` lowers it by 8 (return address pushed) and `ret` raises it by 8 (popped into `rip`). See the table in Chapter 9 §9.2. |
| ch09 ex2 | `max2(7, 12)` = 12 (in `rbx` in GDB), `max2(200, 3)` = 200 (exit status) |
| ch09 ex3 | `highest` over the six scores = 15 |
| ch09 ex4 | `power(3, 5)` = 243. The recursive function keeps the base in callee-saved `rbx`, so it must save the caller's `rbx` first and restore it. |
| ch09 challenge 1 | `sum7(1..7)` = 28. The 7th argument is at `[rsp + 8]` at entry; the caller does `sub rsp, 8` then `push 7` so `rsp` is 16-aligned at the `call`, and `add rsp, 16` afterward. |
| ch09 challenge 2 | `fib(10)` = 55 |
| ch10 ex1 | with capacity 32: a 31- or 32-character name gives `edx = 0`; a 33-character name stores 32 characters and sets `edx = 1`. (Verified by running `readline` with capacity 32 and 31, 32, and 33 characters.) |
| ch10 ex2 | `"42\r\n"` leaves a byte 13 at the end of the line, which is not a digit, so `parse_uint` returns status 2. The solution drops it before parsing; with the fix `42` and `7` are accepted, and the empty line and `abc` are still rejected. |
| ch10 ex3 | option 4 with `ask_number(…, 1, 14)`: 0 and 15 give the range message, `abc` gives "Please type a whole number.", 7 is stored and the sheet shows `Level: 7` |
| ch10 ex4 | the check goes right after the length is known and before anything is copied to `name`; with it, ` Bob` and `Bob ` are rejected and `Bob Ross` is accepted |
| ch10 challenge 1 | `parse_int`: tested `0 -0 +5 -5 42 2147483647 -2147483648` (accepted, with the right values), and `2147483648 -2147483649` (status 3), `- + --5 5- 12a` (status 2), and the empty line (status 1). The limit is one larger for negatives because two's complement has one more negative value than positive. |
| ch10 challenge 2 | [`challenge-bases.asm`](ch10/challenge-bases.asm) reads `FROM TO NUMBER` (bases 2 to 16, written in decimal) and prints the number in the second base, using `value × base + digit` going in and repeated `div` by the base going out. Tested against Python on 1,500 random conversions across all base pairs (including 0 and 4294967295, upper- and lowercase input): no mismatches; also checked `10 17 5` and `1 10 5` (bad base), `2 10 12` (bad digit), `10 16 4294967296` (too big), and lines with too few or too many fields. [`challenge-binary.asm`](ch10/challenge-binary.asm) and [`challenge-octal.asm`](ch10/challenge-octal.asm) are `convert.asm` with shifts `1` and `3` (prefixes `0b` and `0o`, 64-byte line buffer); each was tested against Python on 414 conversions in both directions with no mismatches, and rejects a wrong digit, an empty number, and values above 4294967295. |

*Build note for ch10 files:* these include `io.inc`, so assemble with `llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I ../../../projects/ose-character-manager/lib/ FILE.asm -o x.o && ld -o x x.o`.
| ch11 ex1 | 2d6 × 3600 with seed 2024: sums 2..12 observed `104 209 307 410 501 569 498 403 300 195 104`, expected `100 200 300 400 500 600 500 400 300 200 100`; identical to the Python model |
| ch11 ex2 | `mod 10` over 256 values: results 0–5 occur 26 times and 6–9 occur 25 times (256 = 10×25 + 6); below 250 every result occurs 25 times; matches exact arithmetic |
| ch11 ex3 | 101 natural 20s in 2000 d20 rolls with seed 99 (expected about 100; a count is a random variable, so it varies by about ±10 for a different seed); identical to the Python model |
| ch11 ex4 | `4d6, drop the lowest`, seed 5: `10 13 15 14 18 14`; identical to the Python model |
| ch11 challenge | (design question; one answer) seed on first use inside `rng_next32` if the state is 0 — but make that a visible, documented behavior; silently hiding a forgotten seed also hides the fact that the program's rolls are no longer reproducible when you wanted them to be |
| ch11 doc | `CPUID.01H:ECX[30]` is the `rdrand` bit (SDM Vol. 1 §7.3.17 and the `RDRAND` entry state it); on this machine `grep -m1 -w rdrand /proc/cpuinfo` lists it |

*Build note for ch11 files:* they include `io.inc` and `random.inc`: `llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I ../../../projects/ose-character-manager/lib/ FILE.asm -o x.o && ld -o x x.o`.
| ch12 ex1 | `{u8 a; u16 b; u8 c; u32 d; u8 e}`: `a@0 b@2 c@4 d@8 e@12`, size 16. Reordered `{u32 d; u16 b; u8 a; u8 c; u8 e}`: `d@0 b@4 a@6 c@7 e@8`, size 12 (9 bytes of data rounded up to a multiple of 4). Checked with GCC (`ex1-layout-check.c`). |
| ch12 ex2 | after inserting `.gold: resd 1` after `.xp`, `character_size` is **56** (was 52) and every later offset moved by 4, yet no other file changed and all 12 tests still passed: the program uses `character.field` names, never numbers. (Tested on a scratch copy of the library.) |
| ch12 ex3 | `character_copy` with `mov ecx, character_size` / `rep movsb`: after changing the copy's level to 5, the source still shows level 1, and the copy's name is `Hero` |
| ch12 ex4 | option 6 with `ask_number(…, 1, 4)`, then `dec eax` and store in `class_id`: `0` and `5` give the range message, `abc` gives "Please type a whole number.", `3` gives `Class: Magic-User` |
| ch12 ex5 | [`ex5-two-layouts.asm`](ch12/ex5-two-layouts.asm): totals the same hit points in both layouts and counts the distinct 64-byte lines read. N = 3: records 2 lines, column 1 line; N = 16 (`--defsym N=16`): records 13 lines, column 1 line. Same total either way (33; 280). |
| ch12 challenge | `party_total_level` computes each record's address with `imul rdx, rcx, character_size`; levels 1, 2, 3 give exit status 6 |
| ch13 ex1 | binary search for 14 in 2, 4, …, 40: mid = 10, 5, 8, 7, 6, found in **5** comparisons (linear search: 7); `ex1-binary-trace.py` |
| ch13 ex2 | selection sort of 29 3 17 8 41 5 23 11 2 19 → `2 3 5 8 11 17 19 23 29 41`, **45** comparisons (n(n−1)/2, whatever the order) |
| ch13 ex3 | "Pip" → Pip Underbough; "Isolde V" → Isolde Verrane; "Zed" → no match; a text longer than the name → no match |
| ch13 ex4 | changing `jbe .place` to `jae .place` sorts descending: `41 29 23 19 17 11 8 5 3 2` |
| ch13 challenge | levels 3, 1, 2, 1 → Pip (1), Brannoc (1), Isolde (2), Zenobar (3): the two level-1 characters keep their order |
| ch14 ex1 | asking `mem_usable` first: **1** resize for 1000 numbers (4000 bytes fit in the 4080 usable bytes of the first page), **2** for 1100 (4400 bytes need a second page) |
| ch14 ex2 | `bump_alloc` on `brk`: blocks of 10, 100, 1 bytes start 16 and 112 bytes apart (sizes rounded up to multiples of 16); an absurd size returns 0 because the kernel keeps the old break; it cannot free one block because `brk` only moves the end |
| ch14 ex3 | freeing twice in a row: segmentation fault (`mem_free` reads the header from unmapped memory), exit 139. Free A, allocate B (same address: yes), free A again: unmaps B, so the next write to B faults, exit 139 |
| ch14 ex4 | `cap + cap/2 + 1` for 1000 numbers: capacity **1064**, **16** resizes (an independent Python simulation of the rule gives the same) |
| ch14 challenge | `mem_dup` of "Brannoc", copy changed to "Frannoc": the original still prints `Brannoc` |
| ch15 ex1 | [`ex1-brackets-angle.asm`](ch15/ex1-brackets-angle.asm): `<([])>` balanced; `<(>)` not balanced (`>` at position 3 does not match `(` from position 2); `<` never closed; a lone `>` unexpected; `(a<b>)` balanced. Only the opener and closer comparisons changed. |
| ch15 ex2 | `SLOTS = 4` and `SLOTS = 16` both equal the Python model on 3,000 random commands (the model's capacity changed to match). `SLOTS - 1` is `0b111` for 8 and `0b101` for 6; with `0b101` the `AND` can only produce the slots 0, 1, 4, and 5. See the solution to the broken program, `debugging/solutions/15-ring-six/`. |
| ch15 ex3 | [`ex3-vec_functions_dword.inc`](ch15/ex3-vec_functions_dword.inc): with `rep movsd` in the backward copy of `vec_insert`, `vec_test` still prints 13 `ok` and no `FAIL` (its elements are 4 and 52 bytes, both multiples of 4). It would be wrong for a vec of 1-byte elements (or any size that is not a multiple of 4): `rep movsd` would copy four times as many bytes as there are elements, so the byte count would have to change too. |
| ch15 ex4 | [`ex4-list-count.asm`](ch15/ex4-list-count.asm): `c` on `f 1`, `f 2`, `b 3` prints `count: 3`; after `r 2`, `count: 2`; after a failed `r 9`, still 2; after `v`, still 2; on an empty list, 0. It walks the list, so `c` is O(*n*) and `f`, `b`, `r` are unchanged. A counter would make `c` O(1) and add one store to every `f`, `b`, and `r` (and `r` must only decrement when something was removed). |
| ch15 challenge | [`challenge-postfix.asm`](ch15/challenge-postfix.asm): `3 4 + 2 *` = 14. Errors tested: `1 +` (stack underflow), `3 5 -` (negative result), `4294967295 1 +` (overflow), an empty line (empty expression), `1 2` (too many values), `3 x +` (bad token). Equal to the independent Python model (`challenge-postfix-model.py`) on 3,000 random expressions, mostly valid, some broken in assorted ways. |
| ch16 ex1 | `stride_16`, `stride_32`, `stride_64` are within about 10% of each other (the same lines are fetched). With `WORK=268435456` (256 MiB, certainly beyond the caches): 117, 118, 116 ms, and `stride_128` 216 ms. With `WORK=8388608` (8 MiB, in the L3 cache) everything takes 0 to 2 ms, too little to compare. `stride_128` against `stride_64` was slower in each of six repeated runs (35 to 45 ms against 21 to 36 ms), so the slowdown is real; the cause was not investigated. |
| ch16 ex2 | [`ex2-columns-hp.asm`](ch16/ex2-columns-hp.asm): `m` is `total_hp`, a loop like `total_xp` but with `movzx edx, word ptr [rdi + rcx*2]` (the column is 2 bytes wide, so the stride is 2 and each value is widened before `add`). `check_ch16.py` checks the totals 0, 20, 22 (after a heal), and 16 (after `x 0`). |
| ch16 ex3 | With `N=1000003` and the `.error` removed, `MODE 3` prints the right checksum (511281622): the loop reads four values at a time, so it reads one past the end, and that value is zero padding the assembler left after `xp_col` (a column of 4,000,012 bytes is followed by padding to the next 64-byte boundary). Correct by luck about layout, not by design. The fix: run the vector loop to `rsi = start + (N & ~3) * 4`, then a scalar loop to the real end. |
| ch16 ex4 | Slide-down: 63 characters × 4 columns = 252 loads and 252 stores to remove index 0 of 64. Swap-remove: 4 loads and 4 stores. Pay for sliding only when order matters (§16.7). |
| ch16 ex5 | One block of `capacity × 49` bytes holding the columns one after another: column *k* starts at `base + capacity × (sum of the sizes of columns 0 to k−1)`, so **every column's address depends on the capacity**, and growing means allocating a new block and copying each column to its new place (seven copies, with different offsets), not one `realloc`. Index arithmetic in `party_get` becomes `base + capacity × column_offset + i × size`; `party_init`, `party_push`, `party_insert`, `party_remove`, `party_get`, `party_set`, `party_find_name`, and the bulk kernels all change, because none of them can use `vec` any more. In return, four characters need one page, not seven. It is a different library, not a change to this one. |
| ch16 challenge | [`challenge-poison.asm`](ch16/challenge-poison.asm) with `challenge-poison-model.py` (characters with a plain `poisoned` flag) and `challenge-poison-fuzz.py`. `remove_character` first takes the removed index off the list (`unpoison`: the list's own swap-remove), then renames the last character's entry from `last` to `index` (`retarget`), then updates the columns. `python3 -I ch16/check_ch16.py`: 12 random sessions of 1,500 commands equal the model; removing the call to `retarget` makes 2 of the 4 checks fail (a control). |
| ch17 ex1 | FNV-1a("a") = `0xe40c292c` (steps in `ex1-answer.md`); its home slot is 12 of 16, 12 of 32, 44 of 256 |
| ch17 ex2 | growth limit of one half: 1500 keys get 4096 slots and an average displacement of 0.19, against 2048 slots and 1.13 (`ex2-half-load/`, `ex2-answer.md`) |
| ch17 ex3 | `g` prints the slots read; in the table of 17.4 `date`, `berry`, and `grape` read 2, the other five read 1 (`ex3-words-probes.asm`) |
| ch17 ex4 | at 640 live keys tombstones read 4.01 slots per missing key and rebuild 118 times, backward shift 3.18 and never; at 768 the tombstone table rebuilds on every one of the 20000 rounds (`ex4-answer.md`) |
| ch17 ex5 | fold in both the hash (four calls) and the comparison; folding only one makes lookups fail; `e[m` and `E{M` stay different (`ex5-words-nocase.asm`, `ex5-answer.md`) |
| ch17 ex6 | `o WORD`: `hmap_remove`, `hmap_shift(row + 1, -1)`, `vec_remove` on both columns (`ex6-words-ordered.asm`, `ex6-answer.md`) |
| ch17 challenge | `challenge-dedupe.asm`: each distinct line once (pool of bytes + `{offset, length}` entries + hash index), checked against Python's `set` on 12 random inputs |
| ch17 doc | `doc-answers.md` (`hsearch` cannot delete or grow; `IMUL` keeps the low 32 bits and sets CF/OF; keyed hashing against hash flooding; Zig's `removeSlot` is a backward shift) |
| ch18 ex1 | by hand: the full tree (50, 30, 70, 20, 40, 60, 80) has height 3, the sorted one height 7; `ex1-answer.md` has both drawings (made by `draw.py`) |
| ch18 ex2 | `ex2-depth.asm`: `level_of` follows the links itself; `w 50` is level 1, `w 20` level 3 in the tree 50, 30, 70, 20, 60; absent keys say so; 12 random sessions against a Python tree |
| ch18 ex3 | deleting 20 (no child), 30 (one child), 50 (two children): the three node tables in `ex3-answer.md` are exactly what `./bst` prints; the successor 60 moves up and slot 5, then 1, then 3 are on the free list |
| ch18 ex4 | `ex4-pq_functions_max.inc` + `ex4-maxheap.asm`: THREE comparisons flipped (sift-up, the choice of child, sift-down); pops the largest (priority, payload) first; 8 random sessions against a sorted list |
| ch18 ex5 | 64 numbers, `b` against `B`: ascending 63 / 63, descending 116 / 264, shuffled (seed 5) 112 / 138 comparisons |
| ch18 ex6 | about 1,800 to 2,000 levels fit in 64 KiB (2,048 by arithmetic); the explicit-stack walk (`p`) handles 3,000; measured by bisection three times |
| ch18 challenge | `challenge-topk.asm` (+ model and fuzz): the K largest of a stream with a min-heap of K, replacing the root in place with `pq_sift_down`; 12 random sessions equal the model |
| ch18 doc | `doc-levels.asm`: levels of a heap = `bsr` + 1, with 0 tested first (BSR leaves the destination undefined for 0); equals `int.bit_length()` on 15 values |
| ch18 broken | `debugging/broken/18-heap-one-child`: sift-down follows only the left child; pops come out 1 3 4 5 6 7 8 2 9; fixed by choosing the smaller child (`debugging/solutions/18-heap-one-child/fixed.asm`) |
| ch19 ex1 | `a 1 1`, `a 4 4`, `a 3 1`, `a 8 8`, `a 1 16`, `a 16 16` print offsets 0, 4, 8, 16, 32, 48; cursor 64 for 33 bytes of data (31 of padding). Table in `ex1-answer.md`; the arena run is `ex1-offsets.expected`. |
| ch19 ex2 | with `arena_mark`/`arena_release` per iteration the peak stays 150 over 1000 iterations; without release the 4096-byte arena is full after 26 iterations (152 bytes per iteration after the first, because the 100-byte block is aligned to 4), not 27 |
| ch19 ex3 | `pool_init` refuses slot sizes 1, 2, 3 (no room for the 4-byte free-list link) and 65537; 4 and 5 become 8, 8 stays 8, 9 and 16 become 16, 65536 stays 65536 |
| ch19 ex4 | the fifth allocation doubles the pool (capacity 4, then 8); `slot 0 moved: yes`; `handle 0 still reads: 100` |
| ch19 ex5 | after the sequence: `slots: [.][.][30][50]`, `gens: 2 2 1 3`, `free: 0 -> 1 -> end`; the fifth allocation took slot 3 (the head of the free list) and its handle is `3:3`. Drawn step by step in `ex5-answer.md` |
| ch19 ex6 | `text: 12345, arena used: 5`, `text: 7, arena used: 6`, `text: 4000000000, arena used: 16` (a 10-byte request trimmed to the digits written) |
| ch19 challenge | size classes: two pools behind one handle type (class in the top bit of the index); 8 random sessions of 3000 commands equal the model; checked by `check_ch19.py` |
| ch19 doc | answers in `doc-answers.md` (anonymous mappings are zero-filled and `fd` should be -1; `munmap` needs a page-aligned address but not a page-multiple length; Zig's `ArenaAllocator.ResetMode`; the pool's pointer-validity rule; `rep stosb` and the direction flag), each re-checked by `check_ch19.py` |
| ch20 ex1 | `ex1-trace-counts.sh`: sorted 16 numbers: 0 swaps, pivot at index 7; 16 equal: 6 swaps, pivot at 7; reversed: 6 swaps, pivot at 8. Sorted input is the *best* case for the median of three; equal elements still split in the middle because both scans stop on an equal element. |
| ch20 ex2 | `ex2-cutoff.sh`: 2000 random numbers, comparisons for `QUICK_CUTOFF` 3, 12, 64, 2000 = 23550, 23397, 35546, 1019559 (fewest near 12; fewer comparisons is not the same as less time) |
| ch20 ex3 | `ex3-median.asm`: median (lower median) of numbers 0..255 by `count_u8` and a walk over the table; 300 random lines equal the median of the sorted list |
| ch20 ex4 | `ex4-two-keys.asm`: level then name = `argsort` by name, then `sort_idx` by level continuing from that order; the "wrong" restart with `argsort` gives level order only (ties in the original order, not name order) |
| ch20 ex5 | `ex5-bitset-subset.asm`: `bitset_subset` (a & ~b == 0, with `andn`) and `bitset_equal`; 400 random pairs of rows up to 300 bits |
| ch20 ex6 | `ex6-count-equal.asm`: `upper_bound - lower_bound` counts equal elements; 400 random sorted arrays equal `bisect` |
| ch20 challenge | `challenge-radix.asm`: radix sort of 32-bit numbers (four stable counting passes, array -> scratch -> array -> scratch -> array); 300 random lines equal `sorted()`, including values at the byte boundaries |
| ch20 doc | `doc-bitops.asm` + `ANSWERS.md`: `tzcnt(0) = 64` with CF set; `bsf(0)` sets ZF and leaves the destination alone; `bt reg, 70` uses the bit number mod 64; `bt [mem], 70` reaches bit 6 of the next quadword; `man 3 qsort` says the order of equal elements is undefined |
| ch21 ex1 | [`ex1-copy-no-overwrite.asm`](ch21/ex1-copy-no-overwrite.asm): the first run copies; the second says `copyfile: cannot create b: File exists` and exits with status 1. `O_EXCL` with `O_CREAT` makes `open` fail with `EEXIST` (error 17, so `rax = -17`). |
| ch21 ex2 | [`ex2-count-words.asm`](ch21/ex2-count-words.asm): bytes, lines, and words equal `wc -c -l -w` on 300 random files of 0 to 2,000 bytes built from words, runs of spaces, tabs, newlines, carriage returns, form feeds, and 30-character words (so the 16-byte pieces cut words in two). The "inside a word" flag is a register that is not reset between reads. |
| ch21 ex3 | with a 1,000-byte file, `strace -e trace=read` shows **1001** `read` calls for `BUFSZ` = 1, **64** for 16, and **2** for 4096 (the last read returns 0). |
| ch21 ex4 | [`ex4-append-log.asm`](ch21/ex4-append-log.asm): `applog log "first line"` then `applog log "second"` leave a two-line file; `O_APPEND` makes each write go to the end. A bad path prints `applog: cannot append to /nonexistent/x: No such file or directory` and exits with 1; no arguments gives the usage message and status 2. |
| ch21 challenge | [`challenge-wc.asm`](ch21/challenge-wc.asm): lines, words, and bytes per file and a `total` line for more than one file, equal to `wc -l -w -c` in 100 random runs of 1 to 4 files with sizes around the 4096-byte buffer (0, 1, 50, 4095, 4096, 4097, 9000); a missing file is reported on standard error with status 1 and the others are still counted; a directory gives `Is a directory`; no arguments gives the usage message and status 2. |
| ch22 ex1 | [`ex1-watch-130.lldb`](ch22/ex1-watch-130.lldb): the watchpoint stops once, when the balance becomes 130, in `deposit` (the arrow is on the `ret` after the `add`, because a watchpoint stops after the write), with `ecx = 3` and `x/dw &balance` = 130. The conditional *breakpoint* (`-c "$ecx == 2"`) stops **before** the fourth deposit, when the balance is already 130 and `ecx` is 2: a breakpoint stops *before* the instruction, a watchpoint *after* it. |
| ch22 ex2 | `crash`: the core file shows SIGSEGV, fault address `0x7ffff000000c`, the instruction `mov [rax + rdi*4], edi`, and `rax = 0x7ffff0000000` (a made-up pointer) with `rdi = 3`. Two bugs: the pointer must be `lea rax, [rip + table]`, and the index must be at most 2. [`ex2-crash-fixed.asm`](ch22/ex2-crash-fixed.asm) exits with status 99 (`table[2]` after the store). |
| ch22 ex3 | [`ex3-brackets-bug.asm`](ch22/ex3-brackets-bug.asm): 500 random lines shrink with `shrink.py --chars` to the two characters `[]`, which the program calls "not balanced: `]` at position 2 does not match `{`" while the model says balanced. Hypothesis: the check for `]` compares with the wrong opener. The planted line makes `]` require `{`. |
| ch22 ex4 | the log is your own. A complete model is in §22.1 (the six-slot ring), with its rejected first hypothesis and the prediction that confirmed the second. |
| ch22 challenge | [`challenge-trace.lldb`](ch22/challenge-trace.lldb): `timeout 8 lldb -b -s challenge-trace.lldb ./broken \| grep '^lo = '` prints `lo = 0 hi = 10`, `0 5`, `2 5` for the search for 6, then for 7: `0 10`, `0 5`, `2 5`, `3 5`, `3 4`, and `3 4` over and over, which exposes the stuck pair. |
| ch23 Q1 | **`r10`** (`man 2 syscall`, the x86-64 row: `rdi rsi rdx r10 r8 r9`). Not `rcx` because the `syscall` instruction itself overwrites `rcx` with the return address: the Intel manual's `SYSCALL` entry, *Operation*, begins `RCX := RIP; R11 := RFLAGS`. |
| ch23 Q2 | `O_NONBLOCK` is `00004000` in `/usr/include/asm-generic/fcntl.h`: octal 4000 = **2048**. |
| ch23 Q3 | `0x7f 'E' 'L' 'F'` (`man 5 elf`, `EI_MAG0` to `EI_MAG3`); `head -c 4 /bin/ls \| xxd -p` prints `7f454c46`. |
| ch23 Q4 | **4096** bytes: "On Linux, PIPE_BUF is 4096 bytes" (`man 7 pipe`); `#define PIPE_BUF 4096` in `linux/limits.h`. |
| ch23 Q5 | a **null pointer**: "in the new program, `argv[argc]` will be a null pointer" and "the `envp` array must be terminated by a null pointer" (`man 2 execve`). |
| ch23 Q6 | `--triple=<string>`: "Target triple to assemble for" (`llvm-mc --help`). |
| ch23 Q7 | `$@` the target, `$<` the first prerequisite, `$^` all prerequisites. The four-line Makefile printed `target=out.txt first=a.txt all=a.txt b.txt`. |
| ch23 Q8 | 4096 bytes: `getconf PAGESIZE`. |
| ch23 Q9 | **`EINTR`**: "The call was interrupted by a signal before any data was written" (`man 2 write`). The right response is to try again, as `write_all` does. |
| ch23 Q10 | From the Intel manual, entries `DIV—Unsigned Divide`, `INT n/INTO/INT3/INT1—Call to Interrupt Procedure`, `UD—Undefined Instruction`, `SYSCALL—Fast System Call`. `DIV`: *Flags Affected*: "The CF, OF, SF, ZF, AF, and PF flags are undefined"; a zero divisor raises `#DE` (the divide error, SIGFPE), and so does a quotient that does not fit. `INT3` is the one-byte opcode **`CC`**; `UD2` is **`0F 0B`**, and the `UD` description says "The opcodes for this instruction are reserved for this purpose." `SYSCALL` changes **`rcx`** (`RCX := RIP`) and **`r11`** (`R11 := RFLAGS`), and `rax` receives the result. (The copy I read was order number 253665-093US; entries are cited by title because page numbers change between editions.) Checked against `bytes.sh`: `int3` gives `cc`, `ud2` gives `0f 0b`, `div rcx` gives `48 f7 f1`. |
| ch23 Q11 | `man -k 'copy files'` (or `apropos 'copy files'`) lists `cp (1) - copy files and directories`. |
| ch23 Q12 | `getrandom`: number **318**, `flags` in **`rdx`** (the third argument) (`python3 -I syscallinfo.py getrandom`). |
| ch23 Q13 | Three lies in `lying-manual.1`: (1) names may contain "any character, including accented letters": **false**, the program refuses non-ASCII names ("Names may use only letters, digits, spaces and punctuation (plain ASCII)."); (2) `level` "1 to 20": **false**, a file with `level=15` is rejected at that line; the range is **1 to 14**; (3) exit status 3 "End of input before the quit command": **false**, end of input exits with **0**. `check_lies.py` proves each by experiment. |
| ch23 challenge | [`challenge-copyfile.1`](ch23/challenge-copyfile.1): `check_challenge.py` confirms it is valid roff (`groff -man -ww` silent), has the standard sections, covers all four failure messages (`cannot open`, `create`, `read`, `write`) and the exact usage line, that its `/dev/full` example is the program's real output, and that exit statuses 1 and 2 are the real ones. |
| ch24 ex1 | `greeting_len` (made with `.equ`) is exported as an **absolute** symbol: `nm greet.o` prints `0000000000000019 A greeting_len`, a value (25), not an address. See [`ex1-answer.md`](ch24/ex1-answer.md). |
| ch24 ex2 | [`ex2-util.asm`](ch24/ex2-util.asm) exports `shout`; [`ex2-main-with-shout.asm`](ch24/ex2-main-with-shout.asm) calls it. `main.asm` needs an `.extern`/call, `util.asm` needs `.globl shout`; `greet.asm` is unchanged. |
| ch24 ex3 | [`ex3-greet-without-global.asm`](ch24/ex3-greet-without-global.asm): without `.globl greeting_count` the symbol is a lowercase `d` in `nm`, local to the file, and the link fails with an undefined reference in `main.o`. |
| ch24 ex4 | [`ex4-entry-begin.asm`](ch24/ex4-entry-begin.asm) with `ld -e begin`: `readelf -h` prints entry point `0x401000`, the same as `nm`'s `begin`; exits 3. |
| ch24 ex5 | `strip` took `greeter` from 8,960 to 8,504 bytes; `nm` says `no symbols`; the program behaves identically. See [`ex5-answer.md`](ch24/ex5-answer.md). |
| ch24 ex6 | [`ex6-static-vs-dynamic.c`](ch24/ex6-static-vs-dynamic.c): static is about 817 KB vs 16 KB dynamic, 28 vs 29 section headers, `ldd` lists `libc.so.6` only for the dynamic one. |
| ch24 challenge | [`challenge-ping.asm`](ch24/challenge-ping.asm), [`challenge-pong.asm`](ch24/challenge-pong.asm), [`challenge-main.asm`](ch24/challenge-main.asm): `ping(4)` exits with 10. Each object file has an `U` for the other's name; the linker resolves all names after reading every file, so the order does not matter. |
*Build note for ch24 files:* `python3 -I ch24/check_ch24.py` (run from `exercises/solutions/`) builds and checks ex1, ex4, ex5 and ex6.
| ch25 ex1 | `hello_puts`: `ltrace` shows `puts("Hello from assembly, printed by "...) = 44`, `strace` one `write(1, ..., 44) = 44`. `printf_demo` on a pipe: **one** `write` of **74** bytes (45 + 29); on a terminal (run under `script`): **two** writes, 45 and 29 bytes, because the library flushes at each newline. |
| ch25 ex2 | [`ex2-args-reverse.asm`](ch25/ex2-args-reverse.asm): `./ex2 a b c` prints `c`, `b`, `a`, and then the program's own name. |
| ch25 ex3 | [`ex3-rand.asm`](ch25/ex3-rand.asm) prints `1 1 6 4 5` for `srand(42)` on this machine (glibc 2.43); [`ex3-rand-reference.c`](ch25/ex3-rand-reference.c) prints the same. (The numbers belong to the library version.) |
| ch25 ex4 | [`ex4-strftime-date.asm`](ch25/ex4-strftime-date.asm) prints `1970-01-01`. The frame is 8 + 56 + 32 = 96 bytes, a multiple of 16. (My first version reserved 104 and worked by luck, since `strftime` with these letters does not need the alignment.) |
| ch25 ex5 | [`ex5-align-probe.asm`](ch25/ex5-align-probe.asm) prints `rsp mod 16` = **8, 0, 8, 0** for 0, 1, 2, 3 pushes. A function with **1 or 3** pushes (an odd number) can call without adjusting. |
| ch25 ex6 | [`ex6-max3.asm`](ch25/ex6-max3.asm) with [`ex6-max3.c`](ch25/ex6-max3.c): agrees with C on 100,000 random triples. The conditional is `cmovl` (signed less); `cmovb` (unsigned) would give wrong answers for negative numbers. |
| ch25 ex7 | [`ex7-greet-exit-length.asm`](ch25/ex7-greet-exit-length.asm): `ExitProcess(ebx)`. Under Wine the exit statuses for `Zoe`, `Mira`, and empty input are 3, 4, and 0. |
| ch25 challenge | [`challenge-sortnames.asm`](ch25/challenge-sortnames.asm): prints `Ann: 9`, `Bo: 12`, `Mira: 14`, `Zoe: 17`. The comparator is called by `qsort` with `rsp` 8 off a multiple of 16, and it makes a call (`strcmp`), so it needs one `push` for alignment. |
| ch26 ex1 | `./character -- --help < /dev/null`: after `--`, `--help` is a file name. Standard output: `Could not read --help: No such file or directory.`; standard error: `character: cannot start with --help`; status 1. |
| ch26 ex2 | At start `party` has length 4, capacity 4, element size 52. After adding a fifth character: length 5, capacity **8**, and the storage pointer is a **different** block (the vec asked the allocator for a bigger block, copied the records, and freed the old one). Pointers from `mem_alloc` end in `0x010` (the 16-byte header). |
| ch26 ex3 | `callgraph.py --callers vec_free`: `_start` (at quit: frees `party` and `undo`), `load_path` (frees the old party and the old undo stack when a file is accepted, and the half-built `ps_vec` when it is rejected), `save_party` (frees `out_vec`, the text it built to write). |
| ch26 ex4 | [`ex4-leak-rejected.patch`](ch26/ex4-leak-rejected.patch) removes the free of `ps_vec` on the rejected-file path. The first version of `check_leaks.py` did **not** catch it (it only loaded good and missing files); the current one does, in the session that loads `rejected.ini`. The comment in `persist.inc` that says the free is required: "On failure ps_vec holds a partly built party that the caller must vec_free". |
| ch26 ex5 | The two lines "a full disk (/dev/full)" and "a closed standard output" of `check_cli.py` fail (status 0 instead of 1). Better than a human noticing because it fails the same way on every build, at once. |
| ch26 ex6 | `FAIL  vec_get: callee-saved registers CHANGED, mask 1` (bit 0 = `rbx`). |
| ch26 challenge | [`challenge-list.patch`](ch26/challenge-list.patch): `--list [FILE]` prints the party (option 8's text) and exits 0 without the menu; with no file it lists the four built-in characters; a missing file is status 1. (The patch still prints `Goodbye.` because it leaves through the quit path; `check_ch26.py` checks the list lines and the absence of the menu. Documenting the option in the manual page and `check_cli.py` is left to you.) |
| ch27 ex1 | Changing `bl` does **not** change the color: in text modes `INT 10h AH=0Eh` ignores `BL` and the cells keep attribute `07h` (I read the cells back: `48 07 65 07 6C 07 ...`). [`ex1-color.asm`](ch27/ex1-color.asm) writes the cells itself with `stosw` (`ax` = attribute 1Eh, then the character) into `es = B800h`. |
| ch27 ex2 | `hello_boot` code and data end at byte 61 (0x3D: the message starts at 0x21 and is 28 bytes with its NUL); `boot_modifier` at 331 of 510. (`nm -n` on the object file shows the last label; add the string length.) |
| ch27 ex3 | [`ex3-roll.asm`](ch27/ex3-roll.asm): `read_number` returns `cx = FFFFh` for the `r` key; `main` tests for it and prints `Rolled 3d6: N`. The generator is `state = state * 25173 + 13849` seeded from `INT 1Ah`, using the high byte of each result. |
| ch27 ex4 | [`ex4-aliases.asm`](ch27/ex4-aliases.asm): `0040:0100`, `0050:0000`, `0001:04F0` and `0000:0500` are the same byte (physical `0x500`); `0100:F500` is `0x10500`, a different byte. Output: `QQQQ.` |
| ch27 ex5 | [`ex5-hex32.asm`](ch27/ex5-hex32.asm) prints `0xDEADBEEF`; the disassembly shows `66 b8 ef be ad de` for `mov eax, 0xDEADBEEF`. |
| ch27 ex6 | [`ex6-stage1.asm`](ch27/ex6-stage1.asm) (`al = 2`) and [`ex6-stage2.asm`](ch27/ex6-stage2.asm): sector 2 is at `7E00h`, sector 3 at `8000h`; the second sector ends where `.org 512` is. |
| ch27 challenge | [`challenge-compare.asm`](ch27/challenge-compare.asm): e.g. `12` and `15` give `First 12 (mod 0), second 15 (mod +1): the second is higher.`; equal scores give `equal.` |
| ch28 ex1 | [`ex1-color.asm`](ch28/ex1-color.asm): `SetAttribute(ConOut, 0x1E)` (yellow on blue), print, then restore 0x07; the colour is visible only as escape codes on the serial line (`ESC[33;44m`-style: the test checks the codes 33 and 44), and the attribute must be restored because it stays in force after the program returns |
| ch28 ex2 | [`ex2-time.asm`](ch28/ex2-time.asm): `RuntimeServices->GetTime(&time, NULL)` into a 16-byte `EFI_TIME`; prints `Date: 2026-11-17 04:45:28`. The guest's clock is the virtual RTC, which QEMU sets from the host's clock in UTC (the test compares with `time.gmtime()` to within two minutes) |
| ch28 ex3 | [`ex3-largest.asm`](ch28/ex3-largest.asm): `Largest Conventional region: starts at 0x1780000, 41964 pages` on this firmware; stride = the descriptor size the firmware reports (48), type at +0, `PhysicalStart` at +8, `NumberOfPages` at +24 |
| ch28 ex4 | [`ex4-reset.asm`](ch28/ex4-reset.asm): `ResetSystem(EfiResetCold)` restarts the machine; QEMU's `-no-reboot` turns "the guest asked for a reboot" into "exit", so the run ends in about two seconds (without it QEMU would boot again, forever) |
| ch28 ex5 | [`ex5-sum5.asm`](ch28/ex5-sum5.asm): the first four arguments in `ecx`, `edx`, `r8d`, `r9d`; the fifth is at `[rsp + 40]` inside the callee (8 for the return address and 32 for the shadow space); `sum5(1, 2, 3, 4, 5) = 15`. `rbx` must be saved by `efi_main`: it is callee-saved in the Microsoft convention |
| ch28 ex6 | [`ex6-pe-answers.md`](ch28/ex6-pe-answers.md): `PE\0\0` at 0x80 (`e_lfanew`, offset 0x3C), machine 0x8664, PE32+ (`020b`), entry RVA 0x1000 (the start of `.text`, file offset 0x400), `ImageBase` 0x140000000, subsystem 10, sections `.text`, `.rdata`, `.idata`; a `.bss` has a size in memory and none in the file; `check_ch28.py` re-derives every number from the file |
| ch28 challenge | [`challenge-shell.asm`](ch28/challenge-shell.asm): `help`, `time`, `mem`, `mod N`, `off`, `Unknown command.`; a line editor with echo and Backspace (scan code 8). `check_ch28.py` runs a scripted session (the rule at 12, 2, 17, 8, 13, `mod 3x`, an unknown command, Backspace three times, then `time`, `mem` and `off`) and compares `mem` with `info.efi` |
| ch28 doc | [`doc-answers.md`](ch28/doc-answers.md): `GetMemoryMap` with a size of 0 returns `0x8000000000000005` (`EFI_BUFFER_TOO_SMALL`) and the size needed (6,000 bytes here: 125 descriptors of 48) ([`doc-buffer-too-small.asm`](ch28/doc-buffer-too-small.asm)); the System Table signature `0x5453595320494249` reads `IBI SYST` and the header is 120 bytes ([`doc-signature.asm`](ch28/doc-signature.asm)); subsystem 10, 11, 12; `-no-reboot`, `fat:rw:`, the serial console |
| ch28 broken | [`debugging/broken/28-sysv-registers`](../debugging/broken/28-sysv-registers/): `OutputString` called with `rdi`/`rsi` (System V habit): OVMF prints `!!!! X64 Exception Type - 0D(#GP ...` with every register, and `RCX` equals the image handle `efi_main` was given (0xe7bc618 in these runs); fixed in [`debugging/solutions/28-sysv-registers`](../debugging/solutions/28-sysv-registers/) |
| ch29 ex1 | [`ex1-blink-timer.asm`](ch29/ex1-blink-timer.asm): Timer 1 CTC, clk/256 (`CS12`), `OCR1A` = 31249: the LED toggles every 500 ms (on at 500.001 ms, then every 500 ms); the routine is `sbi PINB, LED` + `reti` (writing 1 to `PINB` toggles `PORTB`), so it needs no register saves |
| ch29 ex2 | [`ex2-echo.asm`](ch29/ex2-echo.asm): poll `RXC0`, read `UDR0`, wait for `UDRE0`, write `UDR0`; `hello` comes back from simavr (`--send`) and `Zebra 123` from QEMU's serial port |
| ch29 ex3 | `--defsym LED=0 --defsym BUTTON=3` moves the LED to PB0 (Uno pin 8) and the button to PD3 (Uno pin 3); `simrun --led B0 --button D3` shows the game unchanged. [`ex3-answer.md`](ch29/ex3-answer.md); the LED on `A0` (PC0) also needs `DDRC`/`PORTC` |
| ch29 ex4 | [`ex4-cycles.asm`](ch29/ex4-cycles.asm): 3 (`jmp reset`) + 3 (`rcall`) + 3 (`ldi`s) + 5 x 1000 - 1 (loop) + 4 (`ret`) + 1 (`cli`) + 1 (`sleep`) = **5014** cycles, as `simrun` reports; 3 cycles are spent before the first instruction of `reset` (the vector `jmp`) |
| ch29 ex5 | [`ex5-squares.asm`](ch29/ex5-squares.asm) prints `0 1 4 9 16 25 36 49 64 81` with `lpm r24, Z+`; `lds` reads the data space, not flash, so a table in flash needs `lpm` and Z = the table's byte address |
| ch29 challenge | [`challenge-morse.asm`](ch29/challenge-morse.asm): SOS from a table of 17 durations in flash, timed from the 1 ms interrupt; 18 LED edges, each within 1.5 ms of the model in `check_ch29.py` (on at 0, off 100, on 200, ... off 2700 ms) |
| ch29 doc | [`doc-answers.md`](ch29/doc-answers.md): UBRR 8 (-3.5 %) and 16 (+2.1 %) for 115200 at 16 MHz; `CS12:CS10` 001/010/011/100/101 = /1, /8, /64, /256, /1024 (measured with [`doc-prescale.asm`](ch29/doc-prescale.asm): 0.625, 5, 40, 160, 640 ms for `OCR1A` = 9999); cycle counts measured by running each instruction 100 times; INT0 = vector 1; LED on PB5, USART on PD0/PD1 |
| ch30 ex1 | [`ex1-hello-three.S`](ch30/ex1-hello-three.S): the greeting three times; `s0` is callee-saved so `puts` keeps the counter (a `t0` counter would be overwritten by `put_char`: the loop would not end after three) |
| ch30 ex2 | [`ex2-echo-flip.S`](ch30/ex2-echo-flip.S): `xori a0, a0, 0x20` flips the case bit of a letter; 27 random lines equal Python's `swapcase()` |
| ch30 ex3 | [`ex3-mtime-delta.S`](ch30/ex3-mtime-delta.S): about 150-200 ticks of 100 ns for N = 1000 and about 12,000-14,000 for N = 2,000,000 on this machine (varies from run to run; the check requires a positive delta and a ratio above 20) |
| ch30 ex4 | [`ex4-checksum.S`](ch30/ex4-checksum.S): `sum = 500, as one byte = 244` |
| ch30 ex5 | [`ex5-cmd-sum.S`](ch30/ex5-cmd-sum.S): `sum 12 30` prints `42`; `sum 5` prints `sum needs two whole numbers.`; 25 random sums are right |
| ch30 ex6 | [`ex6-answer.md`](ch30/ex6-answer.md): RV64 `mul64` is one `mul`; RV32 needs six instructions including `mulhu` (a 64-bit value is a register pair) |
| ch30 challenge | [`challenge-calc.S`](ch30/challenge-calc.S): 130 random lines (including zero divisors, bad input, 18-digit numbers) equal a Python model; `/` and `%` truncate toward zero; `Divide by zero.` is the program's own check, since RISC-V returns -1 |
| ch30 doc | [`ANSWERS.md`](ch30/ANSWERS.md): `addi a0,a0,1` = `0x00150513`; callee-saved `sp`, `s0`-`s11`; SBI `SRST` = `0x53525354`, `DBCN` = `0x4442434E`; the `virt` map (UART `0x10000000`, CLINT `0x2000000`, finisher `0x100000`, RAM `0x80000000`); UART LSR idle = `0x60` |
| ch31 ex1 | [`ex1-answer.md`](ch31/ex1-answer.md): 32-bit x86 Linux: `int 0x80`, number in `eax` (write 4, exit 1), arguments in `ebx`, `ecx`, `edx`, cdecl on the stack; `hello32.asm` contains `cd 80` and no `0f 05` |
| ch31 ex2 | [`ex2-decode.py`](ch31/ex2-decode.py): `0x0b020000` = `add w0, w0, w2` (`sf=0 shift=0 Rm=2 imm6=0 Rn=0 Rd=0`); agrees with `llvm-mc --show-encoding` for three instructions |
| ch31 ex3 | [`ex3-answer.md`](ch31/ex3-answer.md), [`ex3-add3.riscv32.s`](ch31/ex3-add3.riscv32.s): `addw` does not exist on RV32 (`error: instruction requires ... RV64I`); `add` gives `3305b500 3305c500 67800000` against RV64's `3b05b500 ...`: same 12 bytes, opcode `0x33` instead of `0x3b` |
| ch31 ex4 | [`ex4-max2.s`](ch31/ex4-max2.s) (`cmp` + `cmovl`, no branch) and [`ex4-max2.zig`](ch31/ex4-max2.zig): `max2(3, 9) = 9; max2(9, 3) = 9; max2(-1, -5) = -1` |
| ch31 ex5 | [`ex5-inline-stderr.zig`](ch31/ex5-inline-stderr.zig): `write(2, ...)` then `exit(3)`; the text is on standard error only, status 3 |
| ch31 ex6 | [`ex6-layout.c`](ch31/ex6-layout.c), [`.rs`](ch31/ex6-layout.rs), [`.zig`](ch31/ex6-layout.zig): `{u8 a; u16 b; u8 c; u32 d; u8 e}` is 16 bytes in C, Rust `repr(C)` and Zig `extern struct`, and 12 in a plain Rust or Zig struct (the compiler reordered the fields) |
| ch31 challenge | [`challenge-arm.md`](ch31/challenge-arm.md): the six questions for 32-bit ARM and 32-bit MIPS Linux; `add3` = `010080e0 020080e0 1eff2fe1` (ARM, 12 bytes), `00851021 03e00008 00461021` (MIPS, delay slot); `exit7` assembled for both; **assembled and disassembled, not run** (no ARM or MIPS machine or emulator here) |
| ch31 doc | [`doc-answers.md`](ch31/doc-answers.md): `imm6` is the shift amount of `Rm`, `shift=11` is reserved, `add w0, w1, w2, lsl #3` = `0x0b020c20`; `ADDW` sign-extends its 32-bit result (from the specification, not run); MIPS reports errors with a flag in `a3` and a positive `v0` |

*Build note for ch17-ch20 files:* each chapter has a checker: `python3 -I ch17/check_ch17.py`, `ch18/check_ch18.py`, `ch19/check_ch19.py`, `ch20/check_ch20.py` (run from this directory); they build in temporary directories. The Chapter 20 programs also need `-I ../../../chapters/20-sorting-and-bitsets` (for `numbers.inc`) besides the library directory.

*Build note for ch12 files:* they include `io.inc` and `character.inc`: `llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I ../../../projects/ose-character-manager/lib/ FILE.asm -o x.o && ld -o x x.o`.

*Build note for ch13 files:* the assembly ones include `io.inc` (and `character.inc` for ex3 and the challenge): `llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I ../../../projects/ose-character-manager/lib/ FILE.asm -o x.o && ld -o x x.o`. `ex1-binary-trace.py` runs with `python3`.

*Build note for ch28 files:* the assembly ones include `uefi.inc`: `llvm-mc -filetype=obj -triple=x86_64-pc-windows-msvc -I ../../../chapters/28-uefi FILE.asm -o x.o && ld -m i386pep --subsystem 10 -e efi_main -o x.efi x.o`; they run in QEMU with OVMF through `chapters/28-uefi/qemu_uefi.py` (needs `qemu-system-x86` and `ovmf`). `python3 -I ch28/check_ch28.py` builds and checks all of them (it takes about a minute).

*Build note for ch29 files:* the solutions assemble with `llvm-mc -filetype=obj -triple=avr -mcpu=atmega328p -I ../../../chapters/29-arduino` and link with `ld.lld --image-base=0 -T ../../../chapters/29-arduino/link.ld -e __vectors`; `python3 -I ch29/check_ch29.py` does it all (it needs `chapters/29-arduino/sim/simrun` built, which needs `libsimavr-dev`).

*Build note for ch30 files:* `python3 -I ch30/check_ch30.py` builds everything in a temporary directory (llvm-mc, ld.lld, qemu-system-riscv64).

*Build note for ch31 files:* `python3 -I ch31/check_ch31.py` builds everything in a temporary directory (llvm-mc, ld.lld, gcc, rustc, zig); Zig and Rust checks are skipped if the tool is missing.

*Build note for ch27 files:* 16-bit boot code: `llvm-mc -filetype=obj -triple=i386-unknown-none -I ../../../chapters/27-bios FILE.asm -o x.o && ld -m elf_i386 -Ttext=0x7C00 --oformat=binary -o x.bin x.o`, then `qemu-system-x86_64 -drive format=raw,file=x.bin,snapshot=on`. `python3 -I check_ch27.py` builds and tests them all (QEMU is driven through its monitor).

*Build note for ch26 files:* they are patches against `projects/ose-character-manager/ch26-final/` (`patch -p1 < FILE` inside a copy of that directory placed next to a copy of `lib/`). `python3 -I check_ch26.py` (in `exercises/solutions/ch26/`) applies and checks them.

*Build note for ch25 files:* the assembly programs have a `main`, so link them with the C compiler: `llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g FILE.asm -o x.o && clang -o x x.o`. `python3 -I check_ch25.py` (in `exercises/solutions/ch25/`) builds and checks all of them; ex7 needs `llvm-dlltool` (and Wine to run it).

*Build note for ch23 files:* nothing to build. `python3 -I check_answers.py`, `check_lies.py`, and `check_challenge.py` (run from `exercises/solutions/ch23/`) re-derive the answers above from the documentation on the machine; they need the chapter 21 and project programs built.

*Build note for ch22 files:* the assembly ones are stand-alone (`ex2-crash-fixed.asm`) or need `io.inc` (`ex3-brackets-bug.asm`): `llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I ../../../projects/ose-character-manager/lib/ FILE.asm -o x.o && ld -o x x.o`. The `.lldb` files are command files: `lldb -b -s FILE ./program`.

*Build note for ch21 files:* they include `io.inc` and `file.inc`: `llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I ../../../projects/ose-character-manager/lib/ FILE.asm -o x.o && ld -o x x.o`.

*Build note for ch15 files:* they include `io.inc` and `vec.inc`: `llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I ../../../projects/ose-character-manager/lib/ FILE.asm -o x.o && ld -o x x.o`.

*Build note for ch14 files:* they include `io.inc` and `heap.inc` (and `character.inc` where noted in the file): `llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I ../../../projects/ose-character-manager/lib/ FILE.asm -o x.o && ld -o x x.o`. `ex3-double-free.asm` has two variants: add `--defsym TWICE_IN_A_ROW=1` for the first.
