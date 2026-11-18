# Chapter 13 — Algorithms and Complexity

**Prerequisites:** Chapters 6 (loops), 7 (arrays), 9 (functions), and 12 (records and arrays of records).

**By the end of this chapter you can:**
- Say what an **algorithm** is, and measure its **cost** by counting the steps it takes.
- Write a **linear search**, and a **binary search** for sorted data, and explain why one needs 20 comparisons where the other needs a million.
- State a **loop invariant** and use it to argue that a loop is correct.
- Write an **insertion sort**, and predict its best, worst, and typical cost.
- Check an algorithm with edge cases and an independent model.
- Add **Find a character by name** to the OSE character manager.

## 13.1 Same answer, very different work

You have written loops that visit every element of an array. There are usually several ways to get the same answer, and they can differ enormously in how much work they do. An **algorithm** is a precise, step-by-step method for solving a problem. The problem "is 1999998 in this array of a million numbers?" has at least two good algorithms, and this chapter builds both and counts what each one costs.

Why does a book about assembly language care? Because in assembly nothing hides the cost. Every comparison is a `cmp`, every step is a loop iteration you wrote. You can see the work. That makes assembly a good place to learn to **measure** an algorithm instead of guessing.

## 13.2 Counting the cost

To compare algorithms, count something simple that grows with the work. For searching and sorting the usual choice is the number of **comparisons**: how many times the program asks "is this element equal to, or less than, that one?" The count depends on the **size** of the input, which we call *n* (here, the number of elements).

All the routines in this chapter follow one convention: **they return their answer and the number of comparisons they made**. That is not a standard idea; it is a way to make cost visible, and I added it so you can see the numbers yourself. (`read_line` already returned two values in Chapter 10, in `rax` and `edx`.)

File: [`chapters/13-algorithms/algos.asm`](algos.asm). Build and run it with `make` and `./algos`. Everything in this chapter's tables is real output from that program.

## 13.3 Linear search

The simplest search: look at the elements one after another until you find the target or run out.

<!-- listing: algos.asm:36-55 -->
```gas
# linear_search(rdi = array, esi = count, edx = target) -> rax = index, or -1;  rdx = comparisons made
# Look at every element in order until the target is found or the elements run out.
linear_search:
    mov   r8d, edx                  # the target (edx is needed for the result)
    xor   ecx, ecx                  # i = 0
.Llinear_search_next:
    cmp   ecx, esi
    jae   .Llinear_search_missing   # ran out of elements
    cmp   [rdi + rcx*4], r8d        # one comparison: array[i] against the target
    je    .Llinear_search_found
    inc   ecx
    jmp   .Llinear_search_next
.Llinear_search_found:
    mov   eax, ecx
    lea   edx, [rcx + 1]            # elements 0..i were compared: i + 1 comparisons
    ret
.Llinear_search_missing:
    mov   rax, -1
    mov   edx, esi                  # every element was compared
    ret
```

Two details worth noticing. The function returns **−1** for "not found" because −1 can never be a valid index; this is a **sentinel** value, and the caller must check for it (Chapter 10's `read_line` did the same). And the cost is easy to state: if the target is at index *i*, the search makes *i* + 1 comparisons; if the target is absent, it makes *n*. On average, for a target that is present, about *n*/2.

## 13.4 Binary search

If the array is **sorted**, you can do far better. Look at the middle element. If it is the target, you are done. If it is smaller than the target, the target can only be to the right, so the whole left half can be thrown away without looking at it. If it is larger, throw away the right half. Repeat on what is left.

```text
 sorted array of 16 numbers, searching for 11 (index 5):

 index:  0   1   2   3   4   5   6   7   8   9  10  11  12  13  14  15
 value:  2   3   5   7   9  11  13  17  19  23  29  31  37  41  43  47
        [lo                                                         hi)     step 1: mid = 8, 19 > 11, so hi = 8
        [lo                         hi)                                     step 2: mid = 4,  9 < 11, so lo = 5
                     [lo         hi)                                        step 3: mid = 6, 13 > 11, so hi = 6
                     [lo hi)                                                step 4: mid = 5, 11 = 11: found
```

Each step halves the range, so the number of steps is about log₂ *n*: how many times you can halve *n* before reaching 1. For a million elements that is 20.

<!-- listing: algos.asm:57-88 -->
```gas
# binary_search(rdi = array, esi = count, edx = target) -> rax = index, or -1;  rdx = comparisons made
# The array must be SORTED (ascending, unsigned). Invariant: if the target is present, its index is in [lo, hi).
# Each step looks at the middle of that range and throws half of it away.
binary_search:
    mov   r8d, edx                  # the target
    xor   ecx, ecx                  # lo = 0
    mov   r9d, esi                  # hi = count (one past the last candidate)
    xor   r10d, r10d                # comparisons so far
binary_search_again:
    cmp   ecx, r9d
    jae   .Lbinary_search_missing   # the range [lo, hi) is empty: the target is not here
    mov   eax, r9d
    sub   eax, ecx
    shr   eax, 1
    add   eax, ecx                  # mid = lo + (hi - lo) / 2   (hi + lo could overflow 32 bits)
    inc   r10d
    mov   r11d, [rdi + rax*4]
    cmp   r11d, r8d                 # one comparison: array[mid] against the target
    je    .Lbinary_search_found
    jb    .Lbinary_search_go_right  # array[mid] < target: the target can only be to the right
    mov   r9d, eax                  # array[mid] > target: hi = mid
    jmp   binary_search_again
.Lbinary_search_go_right:
    lea   ecx, [rax + 1]            # lo = mid + 1
    jmp   binary_search_again
.Lbinary_search_found:
    mov   edx, r10d
    ret
.Lbinary_search_missing:
    mov   rax, -1
    mov   edx, r10d
    ret
```

The comparison uses `jb` ("below"), the **unsigned** condition from Appendix C §C.4, because the array holds unsigned numbers. Using the signed `jl` on data that has the top bit set would send the search the wrong way (Chapter 5).

> **Cheat sheet.** Appendix C §C.4 (the conditional jumps) and Appendix B §B.5 (`cmp`, `jcc`, `lea`).

### The loop invariant

How do you know a loop like this is right? State what stays true on every pass. This is a **loop invariant**:

> **If the target is in the array at all, its index is in [`lo`, `hi`).**

Check it three times. *Before the loop:* `lo = 0`, `hi = count`, so the range is the whole array. True. *After each step:* if `array[mid] < target`, then every element at or before `mid` is too small (the array is sorted), so the target, if present, is in [`mid + 1`, `hi`), which is exactly what `lo = mid + 1` makes it. If `array[mid] > target`, it is in [`lo`, `mid`), which is what `hi = mid` makes it. *When the loop ends* with `lo ≥ hi`, the range is empty, so the target is not present. And the loop **does** end, because `hi − lo` gets smaller on every pass. (Section 13.10 is a program that forgot that last part.)

Notice the line `mid = lo + (hi − lo) / 2`. The obvious `(lo + hi) / 2` can **overflow** when `lo + hi` does not fit in the register. That bug sat in widely used library code for years:

> **Look it up.** Joshua Bloch, [*Extra, Extra – Read All About It: Nearly All Binary Searches and Mergesorts are Broken*](https://research.google/blog/extra-extra-read-all-about-it-nearly-all-binary-searches-and-mergesorts-are-broken/) (Google Research blog, 2006).

## 13.5 What the counting shows

`algos` searches a sorted array of 1,000,000 numbers (0, 2, 4, … 1999998) for three targets:

<!-- run: ./algos | head -10 -->
```console
$ ./algos
Searching 1000000 sorted numbers (0, 2, 4, ... 1999998):
target 1999998:
  linear search: found at index 999999, 1000000 comparisons
  binary search: found at index 999999, 19 comparisons
target 1000000:
  linear search: found at index 500000, 500001 comparisons
  binary search: found at index 500000, 1 comparisons
target 7:
  linear search: not found, 1000000 comparisons
  binary search: not found, 20 comparisons
```

Look at the three cases. The **middle** element is binary search's lucky case: it looks at the middle first and is done in one comparison. The **last** element is the unlucky case for linear search, a million comparisons against 19. A **missing** target is the worst case for both: linear search checks everything, binary search halves down to nothing in 20 steps.

How the two grow as *n* grows:

| n | linear search, worst case | binary search, worst case |
|---:|---:|---:|
| 10 | 10 | 4 |
| 100 | 100 | 7 |
| 1,000 | 1,000 | 10 |
| 10,000 | 10,000 | 14 |
| 1,000,000 | 1,000,000 | 20 |

(Binary search's worst case is ⌊log₂ *n*⌋ + 1 comparisons.) Multiply the input by 1000 and linear search does 1000 times more work; binary search does about 10 more comparisons. We say linear search is **O(n)** ("order *n*"): its cost grows in proportion to *n*. Binary search is **O(log n)**. This notation, **big-O**, describes how the cost *grows*, ignoring constants like "each step is three instructions". It is a way of saying which algorithm wins when the data gets large.

But binary search has a price: **the array must already be sorted**. Which brings us to sorting.

## 13.6 Sorting: insertion sort

To **sort** is to rearrange the elements into order. There are many algorithms. I chose **insertion sort** because it is short, works in place, and is the way many people sort a hand of playing cards: take the next card and slide it left past every larger card until it fits.

```text
 sorted part | not yet looked at                  the key (4) slides left past 9 and 7
 [ 3  7  9 ] | 4  1  8                           [ 3  7  9 ] 4        before
 [ 3  7  _ ] ← 9 moves right                     [ 3  7  _  9 ]
 [ 3  _  7  9 ] ← 7 moves right                  [ 3  _  7  9 ]
 [ 3  4  7  9 ] 4 is dropped in (3 <= 4 stops)   [ 3  4  7  9 ] | 1  8
```

<!-- listing: algos.asm:90-116 -->
```gas
# insertion_sort(rdi = array, esi = count) -> rax = comparisons made
# Invariant: before step i, array[0 .. i-1] is already sorted. Step i takes array[i] (the key) and slides it
# left past every larger element until it fits, then drops it in.
insertion_sort:
    xor   eax, eax                  # comparisons
    mov   ecx, 1                    # i = 1 (one element is trivially sorted)
.Linsertion_sort_outer:
    cmp   ecx, esi
    jae   .Linsertion_sort_done
    mov   r8d, [rdi + rcx*4]        # the key
    mov   edx, ecx                  # j = i: where the key would go
.Linsertion_sort_inner:
    test  edx, edx
    jz    .Linsertion_sort_place    # reached the front
    inc   eax                       # one comparison coming
    mov   r9d, [rdi + rdx*4 - 4]    # array[j-1]
    cmp   r9d, r8d
    jbe   .Linsertion_sort_place    # array[j-1] <= key: the key belongs at j
    mov   [rdi + rdx*4], r9d        # shift the larger element one place right
    dec   edx
    jmp   .Linsertion_sort_inner
.Linsertion_sort_place:
    mov   [rdi + rdx*4], r8d
    inc   ecx
    jmp   .Linsertion_sort_outer
.Linsertion_sort_done:
    ret
```

The invariant: *before step i, `array[0 .. i-1]` is sorted.* At the start, `i = 1` and one element is trivially sorted. Each step inserts `array[i]` into its place among the sorted ones, so after the step `array[0 .. i]` is sorted. When `i` reaches `count`, the whole array is. The line `jbe .place` (stop when the element before is **less than or equal to** the key) matters: it means equal elements are never swapped past each other. A sort with that property is called **stable**; section 13.10 uses it.

### The cost depends on the input

`algos` sorts the same thousand numbers arranged three ways:

<!-- run: ./algos | tail -7 -->
```console
Insertion sort of 1000 numbers:
  already sorted: 999 comparisons
  (result is sorted: yes)
  reversed:       499500 comparisons
  (result is sorted: yes)
  pseudo-random:  256407 comparisons
  (result is sorted: yes)
```

- **Already sorted** is the *best case*: each key is compared once with its left neighbor and stays put. *n* − 1 = 999 comparisons.
- **Reversed** is the *worst case*: every key slides all the way to the front. That is 1 + 2 + … + (*n* − 1) = *n*(*n* − 1)/2 = 499,500 comparisons. (The sum of 1 to *k* is a famous formula; if you want to see why it works, pair the first with the last.)
- **Pseudo-random** lands in between, near *n*²/4: here 256,407 against a quarter of a million.

The cost grows with the **square** of *n*, so we say insertion sort is **O(n²)** in the worst and typical case, and **O(n)** in the best case. The square is what makes it hurt on big data:

| n | worst case, *n*(*n* − 1)/2 |
|---:|---:|
| 10 | 45 |
| 100 | 4,950 |
| 1,000 | 499,500 |
| 10,000 | 49,995,000 |

Ten times more data costs a hundred times more work. Insertion sort is a fine choice for small arrays, or arrays that are nearly sorted already; for large ones, the library sorts of Section 13.14 do far better (about 9,000 comparisons for the same thousand numbers).

> **Look it up.** The classic references are Donald Knuth, [*The Art of Computer Programming, Volume 3: Sorting and Searching*](https://www.informit.com/store/art-of-computer-programming-volume-3-sorting-and-searching-9780201896855), and Cormen, Leiserson, Rivest, and Stein, *Introduction to Algorithms* (MIT Press), which covers insertion sort, binary search, loop invariants, and big-O in its first chapters.

## 13.7 Is it correct? Testing an algorithm

An algorithm that returns the wrong answer quickly is not useful. Two habits from this chapter's code:

**Test the edges.** The interesting inputs are the extremes: the target that is first, last, in the middle, smaller than everything, larger than everything, and absent between two elements; arrays of 0, 1, and 2 elements; already-sorted and reversed input; duplicates. `algos` tries the last element, the middle, and a missing one, because those are where off-by-one errors in a search show.

**Check the result with something independent.** `is_sorted` (in `algos.asm`) is not part of the sort; it is a separate loop that verifies the sort's output, so a bug in the sort cannot hide itself. And [`model.py`](model.py) is a second implementation of every algorithm, written in Python straight from the definitions, not from the assembly. `make test` runs both and demands that they print **exactly the same text**, every comparison count included:

<!-- run: python3 -I model.py > m.out; ./algos | diff -q m.out - > /dev/null && echo 'pass  assembly output equals the Python model'; ./algos | diff -q expected.out - > /dev/null && echo 'pass  expected.out'; rm -f m.out -->
```console
$ make test
pass  assembly output equals the Python model
pass  expected.out
```

When two programs written separately agree on 1,000,000-element searches and on a 256,407-comparison sort, a shared mistake is unlikely. (The Zig insertion sort of Section 13.14, a third implementation, also made exactly 256,407 comparisons.)

## 13.8 OSE milestone: find a character by name

File: [`projects/ose-character-manager/ch13-search/character.asm`](../../projects/ose-character-manager/ch13-search/character.asm)

So far the program has had one character. To have something to search, the program now holds a **party** of four: an **array of records** (Chapter 12), declared with a small macro that fills each record and lets the assembler count the name's length (`.byte 3f - 2f` between two numeric labels):

<!-- listing: ../../projects/ose-character-manager/ch13-search/character.asm:77-82 -->
```gas
party:
hero:                                   # the first record has two names: party[0] and `hero`
    newchar "Brannoc Thistledown", 0, 1, 8, 10, 12, 14, 9, 15, 11      # class 0 = Fighter
    newchar "Isolde Verrane", 1, 2, 9, 9, 13, 16, 11, 10, 12           # Cleric
    newchar "Pip Underbough", 3, 1, 4, 8, 12, 9, 17, 10, 13            # Thief
    newchar "Zenobar the Grey", 2, 3, 6, 7, 17, 13, 10, 8, 11          # Magic-User
```

Options 1 to 5 still work on the first character (`hero`); Chapter 15 will let you choose which. The new **option 6** asks for a name and runs a linear search over the party. The pieces are small functions, each doing one job:

| Function | Job |
|---|---|
| `name_equal(character*, text, length)` | Does this character's name equal the text, ignoring upper/lower case? |
| `find_by_name(first record, count, text, length)` | Linear search over records: step by `character_size`, stop at the first match. Returns the index (or −1) and how many records it examined. |
| `find_character()` | The menu action: ask, search, show the sheet, report the cost. |

<!-- expect: printf '6\nisolde verrane\nq\n' | ../../projects/ose-character-manager/ch13-search/character => Looked at 2 of 4 characters. -->
<!-- expect: printf '6\nisolde verrane\nq\n' | ../../projects/ose-character-manager/ch13-search/character => Name:  Isolde Verrane -->
<!-- expect: printf '6\nisolde verrane\nq\n' | ../../projects/ose-character-manager/ch13-search/character => Class: Cleric    Level: 2 -->
```console
$ printf '6\nisolde verrane\nq\n' | ./character
...
Name to find (not case sensitive): === Character Sheet ===
Name:  Isolde Verrane
Class: Cleric    Level: 2
HP: 9/9   XP: 0
...
Looked at 2 of 4 characters.
```

Three things to learn from `name_equal`:

1. **Compare lengths first.** Names of different lengths cannot be equal, so most mismatches end after one `cmp` without touching a single letter.
2. **Fold case carefully.** To compare "isolde" with "Isolde", both sides are turned to lower case. In ASCII the letters differ in bit 5, so it is tempting to set that bit in every byte (`or al, 0x20`). Don't. That also changes `@` into `` ` ``, `[` into `{`, and so on, so two different punctuation characters would compare equal. The code instead adds 32 **only if** the byte is in `A`–`Z`, using the unsigned-range trick from Chapter 7: `lea r9d, [rax - 'A']`, then `cmp r9d, 25` and `ja`.
3. **A partial name does not match.** "Brannoc" finds nothing; the search is for the whole name. (Exercise 3 changes that.)

### The tests

The 12 tests from earlier chapters still pass, **with one difference**: the menu now has a sixth line, so every expected output changed by exactly that line. I checked this the way Chapter 12 taught: I compared old and new outputs and found 44 changed lines, all of them `6) Find a character by name`, and nothing removed. Then I accepted the new files and added three tests of the search: [names that exist, in different cases](../../projects/ose-character-manager/ch13-search/tests/find-by-name.in); [names that do not exist, a partial name, a double space, an empty line, and one that is too long](../../projects/ose-character-manager/ch13-search/tests/find-not-found.in); and [end of input at the prompt](../../projects/ose-character-manager/ch13-search/tests/find-eof.in). The positions the program reports (2, 4, and 3 records examined) are the positions in the party table.

```console
$ make test
...
pass  tests/find-by-name.in
pass  tests/find-eof.in
pass  tests/find-not-found.in
...
--- dice sanity check
1800 scores, mean 10.493 (expected 10.5)
```

## 13.9 Guided exercises

1. **Trace by hand.** In the sorted array 2, 4, 6, …, 40 (20 numbers), search for 14 with binary search. For each step write `lo`, `hi`, and `mid`. How many comparisons does it take? How many would linear search take? Check yourself against the algorithm (any language), then in the debugger: break at `binary_search_again` (a label without the `.L` prefix, so the debugger can see it; in LLDB add `-K false`) and print `$ecx` and `$r9d` (`lo` and `hi`) each time.
2. **Selection sort.** Write another sort: find the smallest element of the unsorted part and swap it to the front of that part. Count its comparisons on the numbers 29 3 17 8 41 5 23 11 2 19. Does the count depend on the order of the input, as insertion sort's did?
3. **Prefix search.** Change `name_equal` so that "Pip" finds "Pip Underbough". What must you change about the length check? What should a search text *longer* than the name do?
4. **Descending order.** Make insertion sort sort from largest to smallest by changing **one instruction**. Which?

## 13.10 Independent challenge

Sort the party **by level**, lowest first, keeping characters with equal levels in their original order. Insertion sort again, but the elements are 52-byte records: "slide right" means copying a whole record (use `rep movsb` from Chapter 12), and the key needs a spare record to wait in. Test it on levels 3, 1, 2, 1: the two level-1 characters must come out in their original order.

## 13.11 Broken program

[`debugging/broken/13-binary-loops/`](../../debugging/broken/13-binary-loops/) searches the array 0, 2, 4, … 18. Looking for 6 works. Looking for 7 never finishes. Use a debugger breakpoint that prints `lo` and `hi` and continues (LLDB: `-G true -C 'p/d $ecx'`; GDB: a `commands` block; the solution shows both), find the moment they stop changing, and explain the bug using the idea of the **loop invariant** and "what gets smaller each time".

> **Hint.** `break binary_search.again`, then `commands`, `silent`, `printf "lo=%d hi=%d\n", $ecx, $r9d`, `continue`, `end`, then `run`. (The solution has the whole script.)

## 13.12 Documentation exercise

1. In Appendix C §C.4, find the conditional jump for "above" and "below" (unsigned) and for "greater" and "less" (signed). Which pair does `binary_search` use, and what would go wrong on the value `0x80000000` with the other pair?
2. Read `man 3 bsearch` and `man 3 qsort`. How does C's library tell `bsearch` how to compare two elements? What does the comparison function have to return?
3. In the Rust documentation for `slice::binary_search`, read what it returns when the value is *not* found. How does that differ from our `-1`, and what extra information does it give?

## 13.13 Summary

- An **algorithm** is a precise method. Measure its cost by counting a simple step, such as comparisons, as a function of the input size *n*.
- **Linear search** is O(n) and needs no order. **Binary search** is O(log n) but needs sorted data: 20 comparisons for a million elements.
- A **loop invariant** is a statement that is true before the loop and after every pass; with a measure that shrinks every pass, it proves the loop correct and finite.
- **Insertion sort** is O(n²) in the worst case (n(n−1)/2), O(n) in the best, and stable when it stops on "less than or equal".
- Test the edges, and check results with something independent: a verifier and a second implementation.
- Compare names by length first; fold case only for `A`–`Z`.
- Searching by scanning is O(*n*) and binary search needs sorted data. A third way, **hashing**, finds a name in about one step without sorting (Chapter 17); and Chapter 20 adds faster sorts than insertion sort.

## 13.14 Transfer

*Checked:* the code and results below come from the `ch13` files in [`reference/language-checks/`](../../../reference/language-checks/) (rerun with `make`); tested with GCC 15.2, rustc 1.99.1, Zig 0.17.0, Python 3.14.4, glibc 2.43. Each program sorts the same 1,000 pseudo-random numbers as `algos`, counting calls to the comparison, then binary-searches the same 1,000,000 even numbers.

| | sort 1000 numbers | binary search, last element | binary search, absent |
|---|---:|---:|---:|
| **assembly** (this chapter) | 256,407 (insertion sort) | 19 | 20 |
| **C** `qsort` / `bsearch` | 8,728 | 19 | 20 |
| **Rust** `sort_by` / `binary_search_by` | 10,619 | 21 | 21 |
| **Python** `sort` / `bisect_left` | 8,661 | 20 | 20 |
| **Zig** `std.sort.pdq` / `binarySearch` | 11,782 | 19 | 20 |
| **Zig** `std.sort.insertion` | 256,407 | | |

Three lessons from the table:

1. **Libraries sort a thousand numbers with about 9,000 to 12,000 comparisons, against our 256,407.** Their algorithms are O(n log n), not O(n²). Do not write your own sort for real work; the point of writing insertion sort here is to *see* what a sort is. Zig's standard library includes insertion sort too, and counting its comparisons on the same numbers gave exactly 256,407, the same number as the assembly, from a separately written program.
2. **The exact counts differ between libraries and versions.** They are details of each implementation (they changed in the past and may change again), so do not depend on them. The *growth* is the same: about 20 comparisons for a million sorted elements everywhere. (Rust's 21 is its implementation's choice, not a different idea.)
3. **A library search tells you more than a sentinel does.** C's `bsearch` returns a pointer or `NULL`. Zig's `binarySearch` returns an optional index (`null` when absent). Python's `bisect_left` returns the **insertion point**: for the absent 7 it returned 4, the index where 7 would go to keep the list sorted. Rust's `binary_search` returns `Ok(index)` or `Err(insertion point)`; for 7 it returned `Err(4)`. That extra information is exactly what you need to insert into a sorted array. See the Rust [`binary_search`](https://doc.rust-lang.org/std/primitive.slice.html#method.binary_search) documentation and Python's [`bisect`](https://docs.python.org/3/library/bisect.html) module.

The manual pages for the C functions are [`qsort(3)`](https://man7.org/linux/man-pages/man3/qsort.3.html) and [`bsearch(3)`](https://man7.org/linux/man-pages/man3/bsearch.3.html). Python's `list.sort` and Rust's `sort` are documented as **stable**; see Python's [Sorting HOW TO](https://docs.python.org/3/howto/sorting.html) and Rust's [`sort_by`](https://doc.rust-lang.org/std/primitive.slice.html#method.sort_by). (Rust's `sort_unstable` is the one that is not.)

**OSE milestone:** the program holds a party of four character records, and option 6 finds one by name with a case-insensitive linear search that reports how many records it examined; the earlier 12 tests pass with one added menu line, and three new tests cover the search.
