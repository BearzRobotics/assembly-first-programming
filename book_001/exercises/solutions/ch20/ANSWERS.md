# Chapter 20 — answers that are read off a run (SPOILERS)

Every number here is checked by `check_ch20.py` (run it: `python3 -I check_ch20.py`).

## Guided exercise 1 — trace a partition of sorted and of equal elements

`printf 'q 0 1 2 ... 15\n' | ./trace`, counting the `E2` lines (the swaps) and reading the `E3` line (where the pivot lands):

| input (16 numbers) | swaps | pivot lands at index |
|---|---|---|
| sorted `0 1 2 ... 15` | 0 | 7 |
| all equal `5 5 5 ... 5` | 6 | 7 |
| reversed `15 14 ... 0` | 6 | 8 |

Sorted input is the **best** case for this quicksort, not the worst: the median of three *is* the middle element, so the pivot is exactly in the middle and nothing is out of place. The first-element pivot of `naive.inc` is what makes sorted input the worst case. Equal elements still split in the middle because both scans **stop** on an element equal to the pivot (`jb`, not `jbe`): each side swaps the pairs it finds, so `i` and `j` meet in the middle. If a scan skipped over equal elements, `i` would run to the end and the split would be as lopsided as in the naive sort.

## Guided exercise 2 — the cutoff (`ex2-cutoff.sh`)

2000 pseudo-random numbers, library quicksort:

| `QUICK_CUTOFF` | comparisons |
|---|---|
| 3 | 23550 |
| 12 | 23397 |
| 64 | 35546 |
| 2000 (insertion sort only) | 1019559 |

The count is lowest near the default of 12 and rises as the insertion-sort part grows, because insertion sort makes about n²/4 comparisons on a range of n elements. Fewer comparisons is not the same as less time: a comparison inside an insertion sort can cost less than one in a partition (a short loop, no recursion), so a real library chooses its cutoff by measuring time, not by counting comparisons. Measure before changing a constant.

## Documentation exercise — what the manuals say, and what the machine does

1. `man 3 qsort`: *"If two members compare as equal, their order in the sorted array is undefined."* The comparison function must return an integer less than, equal to, or greater than zero. The glibc `qsort` on this machine was **stable** on the 30-item test of `reference/language-checks/ch20_sort.c`; the manual does not promise it, so a program that depends on it is wrong even if it works today. Rust's `sort_unstable` and Zig's `std.sort.pdq` were not stable on the same test.
2. `POPCNT` needs the CPUID feature flag `popcnt` (the first line of `grep -o -w popcnt /proc/cpuinfo | head -1`); `TZCNT` and `ANDN` need `bmi1`. Both were present on the machine used for the book. A program for older processors tests the flag with `CPUID` first.
3. `doc-bitops.asm` prints `tzcnt(0) = 64, CF = 1` and `bsf(0): ZF = 1, destination still 123`. The manual says TZCNT of zero returns the operand size and sets CF; BSF of zero sets ZF and leaves the destination *undefined* (here, unchanged). So `tzcnt` is safe on an empty word and `bsf` needs a test for zero first. (On a processor without BMI1 the `tzcnt` encoding executes as `bsf`, so the result for zero would differ: another reason to test for zero.)
4. `bt reg, 70` takes the bit number modulo 64 (CF = 1 for the word `0x40`); `bt [mem], 70` addresses bit 70 of the memory *beyond* the operand, which is bit 6 of the next quadword (CF = 1 for `{0, 0x40}`). That is the bit-string form; it is a microcoded, slow instruction, and `bitset_test` loads the word and uses the register form.
