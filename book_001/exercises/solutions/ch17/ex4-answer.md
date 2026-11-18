# Chapter 17, exercise 4: churn at a heavier load (SPOILER)

Build with `llvm-mc ... --defsym MODE=0` (tombstones) or `MODE=1` (backward shift), and `--defsym LIVE=640` or `768` (the default is 512). 20000 rounds, the same random numbers each time. Measured, and equal to the Python model in `check_hash.py`:

| live keys (of 1024 slots) | deletion | a missing key reads, on average | longest | table rebuilds |
|---|---|---|---|---|
| 512 (50%) | tombstones | 3.25 | 30 | 49 |
| 512 (50%) | backward shift | 2.23 | 21 | 0 |
| 640 (62%) | tombstones | 4.01 | 43 | 118 |
| 640 (62%) | backward shift | 3.18 | 33 | 0 |
| 768 (75%) | tombstones | 5.61 | 84 | 20000 |
| 768 (75%) | backward shift | 5.61 | 84 | 0 |

At 75% live keys the tombstone table is already at the limit (live plus tombstones may not pass three quarters), so **every single round** needs a rebuild: 20000 rebuilds of 768 insertions each. The lookups read the same number of slots in the end, because after a rebuild there are no tombstones, but the cost moved into the rebuilds. Backward shift pays a little on each delete (it moves the slots that followed the hole) and never rebuilds.
