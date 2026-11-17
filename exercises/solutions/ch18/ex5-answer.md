# Chapter 18, guided exercise 5: heapify against n pushes  (SPOILER)

**Question.** `b` builds a heap from a list with one call to `pq_load` (heapify); `B` builds the same heap with one push per
number. For 64 numbers in ascending order, in descending order, and shuffled, how many comparisons does each take?

**Answer** (measured with `./heap`, `pq_cmps` counted by the library):

| input order | `b` (heapify) | `B` (64 pushes) |
|---|---|---|
| ascending 1..64 | 63 | 63 |
| descending 64..1 | 116 | 264 |
| shuffled (seed 5) | 112 | 138 |

**Why.** A push sifts the new element UP, at most as far as the number of levels above it; ascending input is the best
case (every new element is already larger than its parent: one comparison each, 63 in all) and descending input is the worst
(every new element climbs to the root: 264). Heapify sifts parents DOWN, and half the elements are leaves that need no work,
a quarter can sink one level, an eighth two levels ...: the total is below 2n comparisons for ANY order of the input. The
two methods tie on already-sorted input and heapify wins everywhere else. That is why `pq_load` exists, and why heapsort
begins with a heapify.

**Checked:** `check_ch18.py` runs `heap` on these three inputs and compares every number in the table.
