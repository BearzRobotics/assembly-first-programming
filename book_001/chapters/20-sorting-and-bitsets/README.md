# Chapter 20 — Sorting, Searching, and Bitsets

**Prerequisites:** Chapters 7 (arrays), 9 (functions), 13 (algorithms: counting comparisons, insertion sort, binary search), 14 (dynamic memory), 15 (data structures), and 16 (data-oriented design: columns and indexes).

**By the end of this chapter you can:**
- Write a **quicksort**, explain why its pivot choice matters, and show with a count that a naive version needs 1999000 comparisons to sort 2000 numbers that are already in order.
- Write a **merge sort**, say what **stability** is, and use it to sort by two keys.
- Sort without comparing at all: **counting sort**, and see **radix sort** as repeated counting sort.
- Pass a **comparison callback** to a sort (a call through a function pointer), and measure what the indirect call costs.
- **Argsort**: sort an array of *indexes* by a column and leave the data where it is.
- Write **lower_bound** and **upper_bound** and use them to count equal elements.
- Store a set as a **bitset** and use `bt`, `bts`, `btr`, `popcnt`, `tzcnt`, `shld`, and `shrd` on it; keep a column of bits in step with the characters it describes.
- Add **order** and **mark** commands to the OSE character manager, with every command checked against a model.

<!-- diagrams: 12 -->

## 20.1 Sort a view, not the data

Chapter 13 sorted an array by moving its elements. That is fine for numbers, and it is wasteful for a party of characters stored as columns (Chapter 16): to put the party in name order you would have to move the name, the level, the experience, the hit points, and the other columns of every character, in step, and then do it again for the next order. The data-oriented alternative is to leave the data alone and sort a small array of **indexes**:

```text
    index   |  0        1        2        3          orders: small arrays of indexes
    --------+--------------------------------------
    name    |  Brannoc  Isolde   Pip      Zenobar     by name   [ 0  1  2  3 ]
    level   |  1        2        1        3           by level  [ 0  2  1  3 ]
    hp      |  8        9        4        6           by hp     [ 2  3  0  1 ]
            |  (the columns never move)
```

This is an **argsort**: the result is not the sorted values but *where each of them is*. `order[0]` is the index of the character who comes first; to print that character you read `name[order[0]]`. It costs four bytes per character per order, it leaves every column alone, and you can keep several orders at once. The rest of the chapter builds the sorts that make these arrays (Chapter 20's library is [`lib/sort.inc`](../../projects/ose-character-manager/lib/sort_functions.inc)), then a **bitset** for sets of characters, and uses both in the OSE program.

Every sort here returns, in `rax`, the number of comparisons it made, the convention of Chapter 13. A count is a *fact about the algorithm and the input*, the same on every machine and every run, so it can be checked by a model and quoted in the text. A time is neither, and times in this chapter are marked as one run.

## 20.2 Quicksort

Insertion sort (Chapter 13) is simple and takes about n²/4 comparisons on random input. **Quicksort** does better by *dividing*: choose a **pivot** value, move every element smaller than the pivot to its left and every larger one to its right (the **partition**), put the pivot between them, and sort each side the same way. After the partition the pivot is in its final place, so the two sides never need to be compared with each other.

The partition is the whole algorithm. Two indexes walk towards each other: `i` from the left, `j` from the right. `i` stops at an element that is *not smaller* than the pivot, `j` stops at one that is *not larger*; if they have not crossed, those two elements are on the wrong sides and are swapped. When they cross, the pivot goes where `i` stopped. Here is a real partition of 16 numbers, drawn by [`render_trace.py`](render_trace.py) from what [`trace.asm`](trace.asm) printed while the library's `quick_u32` ran (the library routine contains a hook, `SORT_TRACE`, that is empty in every ordinary build; `trace` defines it):

<!-- run: printf 'q 9 4 7 1 8 3 6 2 5 0 15 11 13 12 14 10\n' | ./trace | python3 -I render_trace.py -->
```text
Partition of indexes 0..15. Median of three: pivot 9 parked at index 14.
index    0   1   2   3   4   5   6   7   8   9  10  11  12  13  14  15
      +---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+
      |  2|  4|  7|  1|  8|  3|  6| 14|  5|  0| 15| 11| 13| 12|  9| 10|
      +---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+
       lo                                                      P   hi

i stopped at index 7 (14), j at index 9 (0): both on the wrong side, swap them.
index    0   1   2   3   4   5   6   7   8   9  10  11  12  13  14  15
      +---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+
      |  2|  4|  7|  1|  8|  3|  6| 14|  5|  0| 15| 11| 13| 12|  9| 10|
      +---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+
       lo                                                      P   hi
                                   i       j

i and j crossed. The pivot goes to index 9: left of it nothing is larger, right nothing is smaller.
index    0   1   2   3   4   5   6   7   8   9  10  11  12  13  14  15
      +---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+
      |  2|  4|  7|  1|  8|  3|  6|  0|  5|  9| 15| 11| 13| 12| 14| 10|
      +---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+---+
       lo                                  P                       hi
```

Read it top to bottom. The pivot is not simply the first element: it is the **median of three**, the middle value of the first, middle, and last elements (here 9, 2, and 10, so 9). Putting those three in order first has two benefits: the first and last elements are guaranteed to stop the scans (so neither index can run off the array), and the pivot is unlikely to be the smallest or largest value. The pivot is then parked next to the end, at `hi - 1`, out of the way of the scans. After one swap, `i` and `j` cross and the pivot goes to index 9: everything to its left is at most 9, everything to its right is at least 9.

The code of the partition loop is the library's. `r10d` holds the pivot, `rcx` is `i`, `r8` is `j`, and `r14` counts comparisons; each of the two scans is a three-instruction loop. (`SORT_TRACE` is the hook: a macro that expands to nothing unless a program defines it.)

<!-- region: quick_partition -->
<!-- listing: ../../projects/ose-character-manager/lib/sort_functions.inc:133-158 -->
```asm
.Lquick_range_part:
.Lquick_range_scan_i:
    inc   rcx
    inc   r14
    cmp   [rbx + rcx*4], r10d
    jb    .Lquick_range_scan_i      # array[i] < pivot: keep going right
.Lquick_range_scan_j:
    dec   r8
    inc   r14
    cmp   r10d, [rbx + r8*4]
    jb    .Lquick_range_scan_j      # pivot < array[j]: keep going left
    cmp   rcx, r8
    jge   .Lquick_range_placed      # the scans have crossed
    SORT_TRACE 2
    mov   eax, [rbx + rcx*4]        # both are on the wrong side: swap array[i] and array[j]
    mov   edx, [rbx + r8*4]
    mov   [rbx + rcx*4], edx
    mov   [rbx + r8*4], eax
    jmp   .Lquick_range_part
.Lquick_range_placed:
    lea   r9, [r13 - 1]
    mov   eax, [rbx + rcx*4]        # put the pivot (at hi - 1) where i stopped: it is now in its final place
    mov   edx, [rbx + r9*4]
    mov   [rbx + rcx*4], edx
    mov   [rbx + r9*4], eax
    SORT_TRACE 3
```

**Why the pivot matters.** A bad pivot makes one side empty and the other nearly everything, and then each partition removes only one element: n − 1 comparisons, then n − 2, then n − 3. That sums to n(n − 1)/2, the cost of insertion sort's worst case. The simplest pivot, the **first element**, is bad in exactly the case you are most likely to meet: input that is already sorted (or all equal). [`naive.inc`](naive.inc) is that version, kept so that you can measure it. [`sortbench.asm`](sortbench.asm) sorts 2000 numbers with each algorithm on four kinds of input, and `bench_table.py` prints the comparison counts (a count is deterministic: it is checked against the model by `check_bench.py`):

<!-- run: python3 -I bench_table.py -->
```text
comparisons, n = 2000               random    sorted  reversed     equal
insertion sort                     1019559      1999   1999000      1999
naive quicksort (first pivot)        25481   1999000   1999000   1999000
quicksort (median of three)          23397     17752     28310     17622
the same, through a callback         23397     17752     28310     17622
merge sort of indexes                19430     11104     10864     11104
counting sort of bytes                   0         0         0         0
```

Read the second row: on random input the naive quicksort is fine (25481), on sorted, reversed, or all-equal input it makes **1999000** comparisons, which is exactly 2000 × 1999 / 2. The median-of-three version (third row) never gets anywhere near that. Look at the first row too: on sorted input insertion sort is the best of all (1999: it does one comparison per element), which is why a library sort often uses it for short or nearly-sorted ranges. And look at the last row, which makes no comparisons at all (§20.5).

<!-- expect: ./bench_naive_sorted => 1999000 -->
<!-- expect: ./bench_quick_sorted => 17752 -->

**Recursion and the stack.** After a partition there are two ranges to sort. The library sorts the **smaller** range by a recursive call and loops on the **larger**. Each call uses 48 bytes of stack (five saved registers and the return address), so the depth of the recursion is the thing to bound: with the smaller-first rule each call works on at most half of its parent's range, so the depth is at most log₂ n (about 20 for a million elements). The naive version recurses on both sides, and on sorted input one side holds almost everything, so its depth is n:

```text
 naive, sorted input: depth n                 smaller-first: depth at most log2 n

 +--------------------------+                 +------------------------------+
 | naive_quick(0 .. 1999)   |                 | quick_range(0 .. 1999)       |
 | naive_quick(1 .. 1999)   |                 |   recurse into the smaller,  |
 | naive_quick(2 .. 1999)   |                 |   loop on the larger part    |
 | naive_quick(3 .. 1999)   |                 | quick_range(smaller half)    |
 | ... 1996 more frames ... |                 | ... at most log2(n) frames   |
 +--------------------------+                 +------------------------------+
```

You can see the difference with a small stack. `ulimit -s 64` gives the process a 64 KiB stack; 2000 frames of 48 bytes need 96000 bytes:

<!-- expect: sh -c '(ulimit -s 64; ./bench_naive_sorted >/dev/null 2>&1; echo status $?)' => status 139 -->
<!-- expect: sh -c '(ulimit -s 64; ./bench_quick_sorted >/dev/null 2>&1; echo status $?)' => status 0 -->

The naive sort on sorted input dies with status 139 (the shell's way of saying "killed by signal 11, a segmentation fault": it ran off the end of the stack); the library's quicksort sorts the same input in the same 64 KiB and exits with status 0. An alternative that avoids recursion altogether keeps the pending ranges in your own **explicit stack** (a `vec` of pairs, Chapter 15), pushes the larger range, and loops on the smaller; it uses the same memory and has the same bound, and it is what you would write if the recursion's stack were not available.

**The cutoff.** For a range of 12 elements or fewer the library calls `insertion_u32` instead of partitioning again (`QUICK_CUTOFF`; it must be at least 3, the size the median of three needs). Exercise 2 varies it.

## 20.3 Merge sort and stability

Quicksort is fast but **unstable**: when two elements are equal, nothing says which one ends up first, and the swaps move equal elements past each other freely. A sort is **stable** if elements that compare equal stay in their original order. That sounds like a nicety, and it is the thing that lets you sort by two keys: sort by the *second* key first, then sort by the *first* key with a stable sort, and elements with equal first keys are still in second-key order. (Exercise 4.) Insertion sort is stable. So is **merge sort**.

Merge sort divides differently: it does no work in the dividing. Treat every element as a sorted run of length 1; **merge** pairs of runs into runs of 2, merge those into runs of 4, and so on until one run is left. The merge takes the smaller of the two front elements until one run is empty, then copies the rest. It needs room to write the result, so it goes back and forth between the array and a **scratch** array the caller provides:

```text
 pass 0 (runs of 1)    | 5 | 1 | 4 | 2 |         merge the pairs, writing into scratch
 pass 1 (runs of 2)    | 1  5 | 2  4 |           merge the pairs again, writing back into the array
 pass 2 (runs of 4)    | 1  2  4  5 |             one run: the answer

 the merge of | 1 5 | and | 2 4 |:       left run     right run     out
                                          | 1 5 |      | 2 4 |
                                  1 <= 2: take the left            | 1
                                  5 >  2: take the right           | 1 2
                                  5 >  4: take the right           | 1 2 4
                                  the right run is empty: copy     | 1 2 4 5
```

Which array holds the data after each pass? The merge sort ping-pongs. Eight elements take three passes, so the last pass writes into `scratch` and the answer is copied back at the end:

```text
                | idx (the caller's array)  | scratch
 start          | 0 1 2 3 4 5 6 7  <- data  |
 after pass 1   |                           | 1 0 3 2 5 4 7 6   <- data   (runs of 2)
 after pass 2   | 1 3 2 0 7 6 5 4  <- data  |                           (runs of 4)
 after pass 3   |                           | 7 1 6 3 5 2 0 4   <- data   (runs of 8: done)
 copy back      | 7 1 6 3 5 2 0 4           |
```

The library's merge sort sorts **indexes**, not values: `sort_idx(idx, n, cmp, ctx, scratch)` rearranges the array `idx` so that the elements it names are in the order `cmp` defines. [`render_trace.py`](render_trace.py) draws every pass of a real run on eight keys, with the key under each index. Notice the two keys that are 1 (indexes 1 and 6): in every run, 1 stays ahead of 6.

<!-- run: printf 'm 5 1 4 2 8 3 1 0\n' | ./trace | python3 -I render_trace.py -->
```text
      index    0   1   2   3   4   5   6   7
      key      5   1   4   2   8   3   1   0

start     idx |  0 |  1 |  2 |  3 |  4 |  5 |  6 |  7 |
          key |  5 |  1 |  4 |  2 |  8 |  3 |  1 |  0 |

runs of 2 idx |  1   0 |  3   2 |  5   4 |  7   6 |
          key |  1   5 |  2   4 |  3   8 |  0   1 |

runs of 4 idx |  1   3   2   0 |  7   6   5   4 |
          key |  1   2   4   5 |  0   1   3   8 |

runs of 8 idx |  7   1   6   3   5   2   0   4 |
          key |  0   1   1   2   3   4   5   8 |
```

**Stability is one comparison.** The merge loop is the library's `merge_two`. The thing that makes it stable is *which element it takes when the two compare equal*:

<!-- region: merge_loop -->
<!-- listing: ../../projects/ose-character-manager/lib/sort_functions.inc:216-238 -->
```asm
.Lmerge_two_loop:
    cmp   r13d, [rsp]
    jae   .Lmerge_two_tail          # the left run is used up
    cmp   r14d, r15d
    jae   .Lmerge_two_tail          # the right run is used up
    mov   esi, [rbx + r13*4]        # i = the left run's next index
    mov   edx, [rbx + r14*4]        # j = the right run's next index
    mov   rdi, [rbp + 8]            # ctx
    inc   qword ptr [rbp + 16]
    call  qword ptr [rbp]           # cmp(ctx, i, j)
    lea   ecx, [r13 + r14]
    sub   ecx, [rsp]                # the output position: l + r - mid
    test  eax, eax
    jg    .Lmerge_two_right         # i sorts after j: take j (the right one)
    mov   eax, [rbx + r13*4]        # otherwise take i (the left one: this is what makes the sort stable)
    mov   [r12 + rcx*4], eax
    inc   r13d
    jmp   .Lmerge_two_loop
.Lmerge_two_right:
    mov   eax, [rbx + r14*4]
    mov   [r12 + rcx*4], eax
    inc   r14d
    jmp   .Lmerge_two_loop
```

`jg` jumps when `cmp` returned a *positive* number, "the left element sorts **after** the right one": only then is the right element taken. On a tie (`eax = 0`) the left element, the one that was earlier in the input, goes first. Change that `jg` to `jge` and the sort still sorts, but ties are taken from the right, which reverses the order of equal elements in every merge. `check_controls.py` does exactly that to a copy of the library and checks that the tests notice (they do: that is a **control**, a test of the tests).

```text
   merge_two                               cmp_col_u32 (the callback)            the key column
 +----------------+    call [rbp]        +---------------------------+         +-----------------+
 | l -> index 3   | -------------------> | reads key[3] and key[5]   | ------> | key[3]  key[5]  |
 | r -> index 5   | <------------------- | returns -1, 0 or +1       |         +-----------------+
 +----------------+    eax = sign        +---------------------------+
```

Two more things to see in the listing. First, `call qword ptr [rbp]` is a **call through a pointer**: `rbp` points to the sort's working record, whose first slot holds the address of the comparison function. Second, the comparison function gets the **index** of each element, not the element: `cmp(ctx, i, j)` returns a negative number, zero, or a positive number, and `ctx` is whatever the function needs to look the elements up (usually the address of a column). The library provides `cmp_col_u8`, `cmp_col_u16`, `cmp_col_u32`, and `cmp_name` (which folds `A`–`Z` to lower case, so that "alder" sorts with "Alder"). Here is the 32-bit one, and notice that it does *not* subtract:

<!-- region: cmp_u32 -->
<!-- listing: ../../projects/ose-character-manager/lib/sort_functions.inc:362-370 -->
```asm
# cmp_col_u32(rdi = column, esi = i, edx = j) -> eax = -1, 0, or +1   (a difference could overflow 32 bits: compare instead)
cmp_col_u32:
    mov   r8d, [rdi + rsi*4]
    mov   ecx, [rdi + rdx*4]
    xor   eax, eax
    cmp   r8d, ecx
    seta  al                        # 1 if column[i] > column[j]
    sbb   eax, 0                    # minus 1 if column[i] < column[j]  (seta does not change the flags)
    ret
```

`seta al` sets `al` to 1 if the first number is above the second; `sbb eax, 0` subtracts the carry flag, which `cmp` set if the first was *below*. The result is −1, 0, or +1. Subtracting the two numbers would be shorter, and it is wrong when they are 2³¹ or more apart; that is the broken program of §20.12.

## 20.4 A callback, or a sort for each type?

`sort_idx` calls a function for every comparison. C's `qsort` works the same way. The alternative is a sort written for one type (`quick_u32` compares `u32` values directly). What does the indirect call cost? [`qsort_cb.inc`](qsort_cb.inc) is the *same* quicksort as `quick_u32` (same median of three, same cutoff, so the same comparisons in the same order), except that each comparison is a `call` through a pointer to a function that gets the *addresses* of two elements, as `qsort`'s does. The two make exactly the same comparisons, so the counts in the table of §20.2 are identical (23397, 17752, 28310, 17622: rows three and four). Only the time can differ. On one run on a million random numbers, on the Ryzen 5 7600X of the other chapters:

| sort of 1000000 random numbers | comparisons | time (one run) |
|---|---|---|
| `quick_u32` (compare inline) | 22256832 | about 45 ms |
| `qsort_cb` (a call per comparison) | 22256832 | about 65 ms |
| `argsort` by merge sort (indexes, callback) | 18715470 | about 83 ms |
| `counting_argsort_u8` (bytes, no comparisons) | 0 | about 2 ms |

The callback made the same sort about 1.4 times slower; the price is real, but not enormous, and it buys one sort that works on anything you can write a comparison for. The merge sort makes *fewer* comparisons (18715470 against 22256832) but takes longer: each comparison reads the key column at two scattered positions, because it compares *indexes*. That is the cost of leaving the data in place; it is usually worth paying when the data is large (a 52-byte character) and not worth it for numbers. And the last row is the subject of the next section.

## 20.5 Counting sort and radix sort

If the keys are small whole numbers, you do not need to compare them at all. A **counting sort** counts how many times each value occurs and then writes the values out in order. The ability scores of a character are 3 to 18, and a level is 1 to 14: in a column of bytes there are at most 256 different values. The counting table *is* the sorted data in compressed form, and it draws as a **histogram**. [`hist.asm`](hist.asm) uses the library's `count_u8` on one line of numbers; this is all 216 outcomes of rolling three dice, 3d6 (the distribution behind the book's ability scores):

<!-- run: python3 -c "print(*[a+b+c for a in range(1,7) for b in range(1,7) for c in range(1,7)])" | ./hist -->
```text
  3 | # 1
  4 | ### 3
  5 | ###### 6
  6 | ########## 10
  7 | ############### 15
  8 | ##################### 21
  9 | ######################### 25
 10 | ########################### 27
 11 | ########################### 27
 12 | ######################### 25
 13 | ##################### 21
 14 | ############### 15
 15 | ########## 10
 16 | ###### 6
 17 | ### 3
 18 | # 1
```

For **sorting the characters** (an argsort) the counts are not enough: you must say *where each character goes*. `counting_argsort_u8` turns the counts into **start positions** with a running sum, then places each index at its value's next free slot. Here it is on the keys `3 1 2 1 3 2 1`:

```text
 keys (level)  index: 0  1  2  3  4  5  6      count each value:   value | 1  2  3
               key:   3  1  2  1  3  2  1                          count | 3  2  2

 start positions (a running sum):      place each index at its value's next slot, in index order
     value | 1  2  3                   (this is what makes the sort STABLE):
     start | 0  3  5                      i=0 key 3 -> slot 5     | . . . . . 0 . |
                                          i=1 key 1 -> slot 0     | 1 . . . . 0 . |
 result:  idx  = | 1  3  6  2  5  0  4 |  i=2 key 2 -> slot 3     | 1 . . 2 . 0 . |
          keys =   1  1  1  2  2  3  3    i=3 key 1 -> slot 1     | 1 3 . 2 . 0 . |   ... and so on
```

<!-- region: counting_place -->
<!-- listing: ../../projects/ose-character-manager/lib/sort_functions.inc:482-501 -->
```asm
.Lcounting_argsort_u8_sums:
    xor   ecx, ecx                  # v
    xor   edx, edx                  # running total
.Lcounting_argsort_u8_sum:
    mov   eax, [rsp + rcx*4]
    mov   [rsp + rcx*4], edx        # value v starts at the total of all smaller values
    add   edx, eax
    inc   ecx
    cmp   ecx, 256
    jb    .Lcounting_argsort_u8_sum
    xor   ecx, ecx                  # i
.Lcounting_argsort_u8_place:
    cmp   ecx, r10d
    jae   .Lcounting_argsort_u8_done
    movzx eax, byte ptr [r9 + rcx]  # the key of element i
    mov   edx, [rsp + rax*4]        # its next free slot
    mov   [r8 + rdx*4], ecx         # idx[slot] = i
    inc   dword ptr [rsp + rax*4]
    inc   ecx
    jmp   .Lcounting_argsort_u8_place
```

The running-sum loop turns each count into "where this value starts", and the place loop is the scatter: `idx[slot] = i`. Because `i` increases and each value's slot only moves forward, equal keys keep their original order: the sort is stable without any comparison deciding it. It costs O(n + k) (here k = 256), not O(n log n): on a million bytes it took about 2 ms in the table of §20.4. You can run it from the command line (`c` is the counting argsort, `m` the merge-sort argsort, both print the indexes):

<!-- run: printf 'm 5 1 4 2 8 3 1\nc 5 1 4 2 8 3 1\nq 5 1 4 2 8 3\nk 5 1 4 2 8 3\n' | ./sorts -->
```text
order: 1 6 3 5 2 0 4
compares: 13
order: 1 6 3 5 2 0 4
compares: 0
sorted: 1 2 3 4 5 8
compares: 11
sorted: 1 2 3 4 5 8
compares: 11
```

Both argsorts give `1 6 3 5 2 0 4`: the same answer, and the two 1s (indexes 1 and 6) stay in order. The two quicksorts (`q`, and `k` through the callback) agree on the answer *and* on the 11 comparisons. **Radix sort** is the same idea for big keys: sort a 32-bit number as four passes of a counting sort, one per byte, from the least significant byte to the most; each pass is stable, so the earlier passes' order survives. That is this chapter's independent challenge (§20.11).

## 20.6 Argsort in the party

`argsort(idx, n, cmp, ctx, scratch)` fills `idx` with 0, 1, ..., n − 1 and then calls `sort_idx`. The OSE program uses four different sorts for the four columns, picking the cheapest that fits:

| column | in memory | sort | why |
|---|---|---|---|
| name | 33-byte entries (a length and 32 characters) | merge sort, `cmp_name` | a string compare; stable, so equal names keep party order |
| level | 1 byte | counting sort | 14 values: no comparisons needed |
| xp | 4 bytes | merge sort, `cmp_col_u32` | too many values to count |
| hit points | 2 bytes | merge sort, `cmp_col_u16` | up to 65535: counting is not worth it |

Sorting by two keys continues from the *previous* order: `sort_idx`, unlike `argsort`, does not refill `idx`, and the second pass has to start from the first pass's result. Exercise 4 shows what goes wrong if it restarts.

## 20.7 Binary search done right: lower_bound and upper_bound

Chapter 13's binary search answers "is the key there?". Two close relatives answer more:

- `lower_bound(key)`: the index of the **first** element that is *not less than* the key (that is, `>= key`), or n if there is none.
- `upper_bound(key)`: the index of the first element that is *greater than* the key.

Between them: the elements equal to the key occupy `lower_bound .. upper_bound - 1`, so there are `upper_bound - lower_bound` of them, found in about 2 log₂ n probes however many there are. And `lower_bound` is where the key would be *inserted* to keep the array sorted. The code is the loop of Chapter 13 with one change of test:

<!-- region: lower_bound -->
<!-- listing: ../../projects/ose-character-manager/lib/sort_functions.inc:506-524 -->
```asm
# lower_bound_u32(rdi = sorted array, esi = n, edx = key) -> eax = the first index whose element is >= key (n if none),
#                                                            edx = probes (elements looked at)
lower_bound_u32:
    xor   eax, eax                  # lo
    mov   ecx, esi                  # hi
    xor   r8d, r8d                  # probes
.Llower_bound_u32_loop:
    cmp   eax, ecx
    jae   .Llower_bound_u32_done
    lea   r9d, [rax + rcx]
    shr   r9d, 1                    # mid
    inc   r8d
    cmp   [rdi + r9*4], edx
    jae   .Llower_bound_u32_left    # array[mid] >= key: the answer is mid or before
    lea   eax, [r9 + 1]             # array[mid] < key: the answer is after mid
    jmp   .Llower_bound_u32_loop
.Llower_bound_u32_left:
    mov   ecx, r9d
    jmp   .Llower_bound_u32_loop
```

When `array[mid] < key` the answer is after `mid`; otherwise it is `mid` or before. `upper_bound` is the same with `<=` in place of `<` (`ja` where this has `jae`). The `edx` result is the number of probes. Try it (the key is the first number, then the sorted array):

<!-- run: printf 'l 5 1 3 5 5 5 7 9\nl 4 1 3 5\nl 0 1 2 3\nl 10 1 2 3\n' | ./sorts -->
```text
lower: 2 (probes 3)
upper: 5 (probes 3)
lower: 2 (probes 2)
upper: 2 (probes 2)
lower: 0 (probes 2)
upper: 0 (probes 2)
lower: 3 (probes 2)
upper: 3 (probes 2)
```

The first line finds the three 5s at indexes 2, 3, and 4: lower_bound 2, upper_bound 5. The second asks for a key that is not there: lower and upper agree, and both say "it would go at index 2". The last two are the edges: before everything (0) and after everything (3, the length).

## 20.8 Bitsets

A **bitset** stores a set of small integers, one *bit* per possible member: bit *i* is 1 if *i* is in the set. A party of 100 characters needs 100 bits; as a column of bytes holding a 0 or 1 it would take 100 bytes, as a bitset about 13 (two 64-bit words, 16 bytes, in this implementation), and a whole-set operation (which of these characters are in *both* sets?) is one instruction per 64 characters. [`lib/bitset.inc`](../../projects/ose-character-manager/lib/bitset_functions.inc) is a growable bitset that works like the `vec` of Chapter 15: a small record that describes storage on the heap.

```text
 the record (16 bytes)               the words (on the heap), 64 bits each

 +----------------+------+------+       word 0: bits 63 ... 2 1 0      word 1: bits 127 ... 65 64
 | data (8 bytes) | len  | cap  |       +-----------------------+      +------------------------+
 +-------+--------+------+------+       | ... 0 1 1 0 0 1 0 1 0 |      | ...                    |
         |        4 bytes  4 bytes      +-----------------------+      +------------------------+
         +------------------------> word 0, word 1, ...    bit i: word i / 64, position i % 64
```

`len` is the number of bits in use, `cap` is how many 64-bit *words* the storage has. One rule makes everything else simple, **the invariant: every bit at or above `len` is 0**. Then counting the ones, or searching for the first one, never has to look at `len` again.

**Test, set, clear, toggle.** Load the word, apply a **bit-test instruction**, store it back. `bt` copies the bit into the carry flag; `bts`, `btr`, and `btc` also set, clear, or flip it. The carry flag always gets the *old* value, which is why these functions can answer "was it marked before?":

<!-- region: bitset_change -->
<!-- listing: ../../projects/ose-character-manager/lib/bitset_functions.inc:244-266 -->
```asm
bitset_change:                      # r9d: 0 = set, 1 = clear, 2 = toggle
    cmp   esi, [rdi + bitset.len]
    jae   .Lbitset_change_bad
    mov   r8, [rdi + bitset.data]
    mov   ecx, esi
    shr   ecx, 6
    lea   r8, [r8 + rcx*8]          # r8 = the address of the word
    mov   rdx, [r8]
    cmp   r9d, 1
    ja    .Lbitset_change_toggle
    je    .Lbitset_change_clear
    bts   rdx, rsi                  # BTS: CF = the old bit, then the bit is set
    jmp   .Lbitset_change_done
.Lbitset_change_clear:
    btr   rdx, rsi                  # BTR: CF = the old bit, then the bit is cleared
    jmp   .Lbitset_change_done
.Lbitset_change_toggle:
    btc   rdx, rsi                  # BTC: CF = the old bit, then the bit is flipped
.Lbitset_change_done:
    mov   [r8], rdx
    setc  al
    movzx eax, al
    ret
```

With a **register** as the bit number, these instructions take it modulo the register size (64): bit 70 of the word `rdx` means bit 6. That is why `i % 64` never has to be computed. (With a *memory* operand and a register bit number, the same instructions address the bit string *beyond* the operand, which sounds convenient and is slow; the documentation exercise tries it.)

**Counting and searching.** `popcnt` counts the ones in a word, and `bitset_count` is a loop that adds one per word. `tzcnt` ("trailing zero count") gives the position of the lowest set bit, and finding the next marked character is "mask off the bits below `from`, then find the first word that is not zero, then `tzcnt` it":

<!-- region: bitset_next -->
<!-- listing: ../../projects/ose-character-manager/lib/bitset_functions.inc:289-317 -->
```asm
# bitset_next(rdi = bitset*, esi = from) -> eax = the index of the first 1 bit at or after `from`, or -1
# Look at the word that holds `from` with the bits below it masked off, then at each following word: the first word that is
# not zero holds the answer, and TZCNT (trailing zero count) says where in the word.
bitset_next:
    mov   r8, [rdi + bitset.data]
    mov   r9d, [rdi + bitset.len]
    cmp   esi, r9d
    jae   .Lbitset_next_none
    add   r9d, 63
    shr   r9d, 6                    # words in use
    mov   edx, esi
    shr   edx, 6                    # edx = the word being looked at
    mov   ecx, esi                  # cl = from % 64
    mov   rax, -1
    shl   rax, cl                   # a mask of the bits at or above `from` (within the first word)
    and   rax, [r8 + rdx*8]
.Lbitset_next_word:
    test  rax, rax
    jnz   .Lbitset_next_found
    inc   edx
    cmp   edx, r9d
    jae   .Lbitset_next_none
    mov   rax, [r8 + rdx*8]
    jmp   .Lbitset_next_word
.Lbitset_next_found:
    tzcnt rax, rax                  # the position of the lowest 1 bit
    shl   edx, 6
    add   eax, edx
    ret
```

```text
 bitset_next(from = 70): bit 70 is in word 1, at position 6. Show the low 16 positions of word 1:

 position      15 14 13 12 11 10  9  8  7  6  5  4  3  2  1  0
 word 1         0  0  0  0  0  0  0  1  0  0  0  0  1  0  0  0     (bits 8 and 3: indexes 72 and 67)
 mask           1  1  1  1  1  1  1  1  1  1  0  0  0  0  0  0     (-1 << 6: keep positions >= 6)
 word & mask    0  0  0  0  0  0  0  1  0  0  0  0  0  0  0  0
 tzcnt = 8, so the answer is 64 + 8 = 72. Index 67 is below `from` and is not found.
```

`bitset_next` skips 64 unmarked characters per iteration. (`tzcnt` is a BMI1 instruction; on a processor that lacks it the same bytes run as `bsf`, which gives the same answer except for a zero operand, where `tzcnt` returns 64 and `bsf` leaves its destination unchanged. This function never calls it on zero.)

**Set operations on whole words.** `or`, `and`, and `andn` (and-not) on two bitsets do 64 members per instruction: union, intersection, and difference. Here are two sets of five characters, `A = 10110` and `B = 11010`, and their combinations (`o` is A or B, `x` is A and B, `m` is A and not B); the program is [`bits.asm`](bits.asm), driven by commands:

<!-- run: printf 'p A 1\np A 0\np A 1\np A 1\np A 0\np B 1\np B 1\np B 0\np B 1\np B 0\no\nw C\nx\nw C\nm\nw C\n' | ./bits | grep -v '^ok' -->
```text
C len 5 count 4 bits 11110
C len 5 count 2 bits 10010
C len 5 count 1 bits 00100
```

**Inserting and removing a bit.** A column of flags that must stay in step with a column of characters has to do what the characters do, and the party's remove slides the later characters down by one place (Chapter 16). For a bitset that is a **shift of everything above index *i*** by one bit, across word boundaries: the bit that falls off the top of one word becomes bit 0 of the next. `shld` ("shift left double") and `shrd` do exactly that: shift a word and fill the vacated bit from another word.

```text
 insert a 1 at index 3 of a 70-bit set: the bits above 3 move up one place, across the word boundary

   before:  word 1 = | .. 69 68 67 66 65 64 |      word 0 = | 63 62 ... 5 4 3 2 1 0 |
   step 1:  (the top word first)   word 1 = word 1 << 1, filled from the top bit of word 0:
            SHLD word1, word0, 1                     the old bit 63 becomes bit 64
   step 2:  word 0 keeps bits 0..2, takes the new bit at 3, and moves its bits 3..62 up to 4..63
```

The loop for the words above the one holding bit `i`, from the top down, so that each word is read before it is changed:

<!-- region: insert_up -->
<!-- listing: ../../projects/ose-character-manager/lib/bitset_functions.inc:127-153 -->
```asm
.Lbitset_insert_at_up:              # for k = top down to w + 1:  word[k] = word[k] << 1 | word[k-1] >> 63
    cmp   eax, edx
    jbe   .Lbitset_insert_at_word
    mov   r8, [rdi + rax*8]
    mov   r9, [rdi + rax*8 - 8]
    shld  r8, r9, 1
    mov   [rdi + rax*8], r8
    dec   eax
    jmp   .Lbitset_insert_at_up
.Lbitset_insert_at_word:            # word w: bits below position b stay, the new bit goes at b, the rest move up one
    mov   ecx, r12d                 # cl = b = i % 64 (shifts use only the low six bits of cl)
    mov   r8, [rdi + rdx*8]
    mov   r9d, 1
    shl   r9, cl
    dec   r9                        # r9 = mask of the bits below b
    mov   rax, r8
    and   rax, r9                   # the low part, unchanged
    not   r9
    and   r8, r9
    shl   r8, 1                     # the high part, one place up
    or    rax, r8
    mov   r10d, r13d
    shl   r10, cl                   # the new bit, at position b
    or    rax, r10
    mov   [rdi + rdx*8], rax
    inc   dword ptr [rbx + bitset.len]
    mov   eax, 1
```

Removing is the mirror image, from the bottom up with `shrd`. Here a four-bit set, an insert in the middle, and a removal at the front:

<!-- run: printf 'p A 1\np A 0\np A 1\np A 1\nw A\ni A 2 1\nw A\nd A 0\nw A\nk A\nn A 1\n' | ./bits -->
```text
ok
ok
ok
ok
A len 4 count 3 bits 1011
ok
A len 5 count 4 bits 10111
removed 1
A len 4 count 3 bits 0111
count 3
next 1
```

`1011` with a 1 inserted at index 2 is `10111`; removing index 0 (a 1, the answer printed is the bit that was removed) leaves `0111`, count 3, and the next set bit from index 1 is at index 1. These are checked against a model that keeps the bits in a Python list: eight sessions of 1500 random commands, long enough that the sets pass 64, 128, and 256 bits, so that every word-boundary case is hit.

## 20.9 OSE milestone: order and mark

The stage [`projects/ose-character-manager/ch20-sorted-views/`](../../projects/ose-character-manager/ch20-sorted-views/) is Chapter 16's program (the party as columns) with three new commands:

- **`o`** asks for a column (1 name, 2 level, 3 xp, 4 hit points) and lists the party in that order **without moving anything**: an argsort over the column, with the sort of §20.6 chosen for it, then one line per character in order, numbered with the character's *party* number (so you can still `9` to choose it).
- **`m`** asks for a character's number and **marks** or unmarks it. **`M`** lists the marked characters.

The marks are a bitset, one bit per character, and the part that needs care is keeping it in step with the party: the party is a set of columns, and the marks are one more column, a column of bits. Every place that adds, removes, or re-inserts a character changes the bitset the same way:

```text
 add a character        remove a character          undo a removal

 party_push             party_remove                party_insert
 bitset_push 0          bitset_remove_at            bitset_insert_at (the saved bit)
                        the bit is saved in the     the entry on the undo stack holds:
                        undo entry, with the        | character: 52 B | index: 4 B | mark: 4 B |
                        character
```

Because the undo entry carries the mark, a character who is removed and then restored comes back marked if it was marked. Here the party has Isolde and Zenobar marked; Isolde is removed (the list shows Zenobar, now number 3, still marked), restored (Isolde is back at 2 and marked), and the party is listed by name:

<!-- run: make -s -C ../../projects/ose-character-manager/ch20-sorted-views character >/dev/null && printf 'm\n2\nm\n4\nr\nIsolde Verrane\nM\nu\nM\no\n1\nq\n' | ../../projects/ose-character-manager/ch20-sorted-views/character | sed -e 's/^> //' -e 's/^[A-Za-z0-9 ()=,-]*: //' | grep -E '^(Marked|Unmarked|Removed|Restored|[0-9]+\. |The party by)' -->
```text
Marked Isolde Verrane.
Marked Zenobar the Grey.
Removed Isolde Verrane. The party now has 3 characters.
Marked characters (1):
3. Zenobar the Grey (level 3)
Restored Isolde Verrane. The party now has 4 characters.
Marked characters (2):
2. Isolde Verrane (level 2)  <- current
4. Zenobar the Grey (level 3)
The party by name (the party itself is unchanged):
1. Brannoc Thistledown (level 1)
2. Isolde Verrane (level 2)  [marked]  <- current
3. Pip Underbough (level 1)
4. Zenobar the Grey (level 3)  [marked]
```

**How it is tested.** There are three kinds of check, and a control for each claim:

- All 27 of Chapter 16's session tests give **exactly** the same output (`tests/same_as_ch16.sh`: the menu has three more lines, and those are removed before comparing). That is the proof that nothing old changed. There are 35 session tests in all, with eight new ones: ordering by each column, ties and case, bad input, an empty party, marks through remove and undo, and a party of 74 so that the marks need a second word.
<!-- expect: ls ../../projects/ose-character-manager/ch20-sorted-views/tests/*.in | wc -l => 35 -->
- A **fuzz test** (`fuzz_sorted.py`) makes eight random sessions of 600 commands (add, remove, undo, choose, mark, list, order, rest, hurt) and computes the output of `o`, `M`, `m`, `8`, and `t` with a model that keeps the party as a Python list and sorts it with Python's stable `sorted`. The program's output must equal the model's, line for line. Chapter 16's own fuzz test also still passes.
- A **control**: `character_markbug` is the same program with one planted bug, that removing a character does not take its bit out of the marks. The same fuzz test must reject it, and `make test` fails if it does not.

## 20.10 Guided exercises

1. **Trace it.** Run `trace` on 16 numbers that are already sorted, on 16 equal numbers, and on 16 numbers in reverse. Count the swap events (`E2`) in each and find where the pivot lands (`E3`). Which of the three is the *best* case for this quicksort? Why do equal elements still split in the middle? (Look at which comparison the scans use: `jb` stops on an equal element.)
2. **The cutoff.** Build `sortbench` with `--defsym QUICK_CUTOFF=3`, `12`, `64`, and `2000` (random data, n = 2000, `ALGO=2`). Record the comparisons. Which cutoff gives the fewest? Is the cutoff with the fewest comparisons necessarily the fastest?
3. **Median without sorting.** Write a program that reads numbers from 0 to 255 and prints their median (the element at index (n − 1) / 2 of the sorted list) **without sorting**, using `count_u8`: walk the table until the running total passes the middle.
4. **Two keys, one stable sort.** Given ten characters, each with a level and a name, list them by level and, within a level, by name. Do it with two passes of `sort_idx` (name first, then level) and then do it wrongly, with the second pass starting from `argsort`'s fresh 0, 1, 2, ..., and compare.
5. **Subset.** Write `bitset_subset(a, b)` (every member of `a` is in `b`) and `bitset_equal(a, b)` using whole-word operations. Hint: *a* is a subset of *b* exactly when `a & ~b` is zero; `andn` computes it.
6. **How many equal?** Write `count_equal(sorted array, n, key)` with `lower_bound_u32` and `upper_bound_u32`. How many probes does it take on 2000 elements, whatever the answer?

Every exercise has a solution that was assembled and run: [`exercises/solutions/ch20/`](../../exercises/solutions/ch20/). `check_ch20.py` builds and checks all of them; `ANSWERS.md` has the ones that are read off a run (exercises 1 and 2, and the documentation exercise).

## 20.11 Independent challenge

**Radix sort.** Write `radix_sort_u32(array, n, scratch)`: sort 32-bit unsigned numbers with **four passes of a stable counting sort**, one per byte, least significant first. Each pass: count the occurrences of the byte, turn the counts into start positions, and place every number in the destination, in order. Do the passes go array → scratch → array → scratch → array, so that the answer ends up in the caller's array with no copy? Test it against a sort you trust on random numbers, on numbers that differ only in one byte, and on the values at the byte boundaries (0, 255, 256, 65535, 65536, 16777215, 16777216, 4294967295). Then ask: for what *n* does it beat `quick_u32`? What would break if one of the four passes were not stable? A worked solution with a model and a random test is in the solutions directory (`challenge-radix.asm`).

## 20.12 Broken program

[`debugging/broken/20-subtract-compare/`](../../debugging/broken/20-subtract-compare/) lists eight characters from least experienced to most, by an argsort of their xp with a comparison callback of its own. It builds, runs, and prints eight lines in an order that is not sorted: two runs, each correct, one after the other. Use the debugger to stop in the callback and look at what it returns for the very first comparison, and explain why it is wrong. Write the root cause in a sentence before you read the solution, and then say which values you would put in a test so that a short test with small numbers would not have missed it.

## 20.13 Documentation exercise

1. `man 3 qsort`: what does the manual promise about two elements that compare equal? What must the comparison function return? (The `C` line of §20.15's output shows what glibc does on this machine. Does the manual allow a program to rely on it?)
2. In the Intel manual, find `POPCNT`, `TZCNT`, `BSF`, and `ANDN`. Which CPUID feature flag does each need? Find the answer on your machine with `grep -o -w -m1 popcnt /proc/cpuinfo` and the same for `bmi1`.
3. `TZCNT` and `BSF` give the same answer for every nonzero input. What does each do for zero? Write ten lines of assembly that run both on zero and compare what they print with what the manual says.
4. `BT reg, reg` and `BT mem, reg` are documented differently: what does the bit number mean in each? Test the memory form on two quadwords, with bit 70.

## 20.14 Summary

- A **sort** puts elements in order; an **argsort** puts *indexes* in order and leaves the data where it is. Sort a view when the data is large, when several orders are needed, or when the data is stored as columns.
- **Quicksort** partitions around a pivot and recurses; its cost is n log n *if the pivot is near the middle*. The first element as pivot costs n(n − 1)/2 on sorted input (1999000 comparisons for 2000 numbers). The median of three, recursion into the smaller side, and an insertion-sort cutoff make it robust.
- **Merge sort** is stable and makes about n log n comparisons whatever the input, at the cost of a scratch array. **Stable** means equal elements keep their order, which is what makes a two-key sort a two-pass sort.
- **Counting sort** does not compare: O(n + k) for keys in a range of k. **Radix sort** repeats it on the bytes of a bigger key.
- A **callback** (`call` through a pointer) makes one sort work for any type; here it made the same quicksort about 1.4 times slower (one run).
- **lower_bound** and **upper_bound** find a key's position, its insertion point, and the count of equal elements.
- A **bitset** is one bit per member: `bt`/`bts`/`btr`/`btc` for single bits, `popcnt` to count, `tzcnt` to find the next, whole-word `or`/`and`/`andn` for set operations, and `shld`/`shrd` to insert or remove a bit and carry across words.
- A comparison function returns the **sign** of the comparison; `a - b` is only the sign if the subtraction cannot overflow.
- Test with a model, with random input, with the data's edges (empty, one, all equal, sorted, reversed, 0 and 2³² − 1), and with a **control**: a planted bug that the test must catch.

## 20.15 Transfer

*Checked:* the numbers below come from [`reference/language-checks/ch20_sort.*`](../../../reference/language-checks/) (rerun with `make ch20` there); GCC 15.2, rustc, Zig 0.17, and Python 3.14, the compiled ones built with optimization. Every program sorts the same 2000 numbers as `sortbench` and counts comparisons with a counting comparator; the line ends with whether the sort kept equal elements in order on a 30-item test.

<!-- run: make -s -C ../../../reference/language-checks -f ch20.mk ch20 -->
```text
######## ch20: the standard libraries' sorts, searches and bitsets (comparison counts on 2000 numbers)
C       qsort (glibc)         random 19425  sorted 10864  reversed 11088  equal 10864  stable: yes
C       lower_bound(5000000) = 592 (hand-written: the library has only bsearch, which found no match)
C       marks {2,5,64,69}: count 4, first set bit at or after 6: 64
Rust    sort                  random 23415  sorted 1999  reversed 1999  equal 1999  stable: yes
Rust    sort_unstable         random 23187  sorted 1999  reversed 1999  equal 1999  stable: no
Rust    partition_point(< 5000000) = 592; binary_search found it: false
Rust    marks {2,5,64,69}: count 4, first set bit at or after 6: 64
Zig     sort.pdq              random 25133  sorted 2011  reversed 7545  equal 2011  stable: no
Zig     sort.block            random 22163  sorted 5628  reversed 7143  equal 5132  stable: yes
Zig     sort.insertion        random 1019559  sorted 1999  reversed 1999000  equal 1999  stable: yes
Zig     lowerBound(5000000) = 592, upperBound = 592
Zig     marks {2,5,64,69}: count 4, first set bit at or after 6: 64
Python  sorted (Timsort)      random 19310  sorted 1999  reversed 1999  equal 1999  stable: yes
Python  bisect_left(5000000) = 592, bisect_right = 592
Python  marks {2,5,64,69}: count 4, first set bit at or after 6: 64
```

Read the table the way you read §20.2's. **Python's `sorted`** (Timsort) and **Rust's `sort`** are *adaptive*, merge-based sorts: on sorted, reversed, or all-equal input they make 1999 comparisons, one per neighbouring pair, because they look for runs that are already in order. Neither can be pushed to n(n − 1)/2 by a sorted input. **Zig's `std.sort.insertion`** made 1019559 comparisons on the random input, the same number as this chapter's insertion sort (the algorithm is the same, so the count must be), and 1999000 on the reversed input, the same as the table of §20.2. Zig's `std.sort.pdq` (pattern-defeating quicksort) is an unstable quicksort that detects sorted input (2011 comparisons, not n²/2), and `std.sort.block` is a stable block sort (it made 5628 on sorted input, more than the others, and still far below n²/2). **C's `qsort`** in this glibc happened to be stable on the 30-item test, but the manual says the order of equal elements is undefined, and Rust's `sort_unstable` and Zig's `pdq` were not stable. The standard libraries have the **lower_bound** of §20.7 under different names (`partition_point` in Rust, `std.sort.lowerBound` in Zig, `bisect_left` in Python); C has only `bsearch`, which finds *a* match (or none, as here, where the key is absent) and so does not do the job, and the C line says its `lower_bound` was written by hand. All of them gave index 592 for the same key.

For bitsets: C has only the operations (`__builtin_popcountll`, `__builtin_ctzll`, the same instructions as §20.8) and you write the words yourself; Rust has `count_ones` and `trailing_zeros` on integers; Zig has `std.bit_set.DynamicBitSet` (growable, like this chapter's) and `StaticBitSet`; Python's arbitrary-length `int` is a bitset (`int.bit_count()`, `x & -x` isolates the lowest set bit). All four agreed: the marks 2, 5, 64, 69 are four bits, and the first one at or after 6 is 64.

**OSE milestone:** the stage `ch20-sorted-views` adds `o`, `m`, and `M` to Chapter 16's program: 35 session tests, two fuzz tests (Chapter 16's and a new one), and a control. The party's marks are a bitset kept in step through add, remove, and undo. (The finished program of Chapter 26 does not carry them forward: this milestone is a branch of the project, which starts from `ch16-columns` and does not feed the later stages, so the later chapters build on Chapter 15's party as before.)
