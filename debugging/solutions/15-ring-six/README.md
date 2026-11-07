# Solution — 15-ring-six  (SPOILER)

**Symptom:** with six slots, `e 1` through `e 6` all report `enqueued`, but `p` prints `queue: 3 4 3 4 5 6`. Two of the six numbers are gone and two others appear twice. The program never reports an error. Dequeuing gives `3` and `4` first instead of `1` and `2`.

**Root cause:** the wrap-around is `and eax, SLOTS - 1`, which computes "index mod `SLOTS`" **only when `SLOTS` is a power of two**. For 8, `SLOTS - 1` is `0b111`: all ones, so `AND` keeps the low three bits, which is exactly the remainder after dividing by 8. For 6, `SLOTS - 1` is 5, `0b101`, with a hole in the middle. `AND` with that mask can only ever produce the numbers 0, 1, 4, and 5; and 2 and 3 are unreachable. The six enqueues compute `(head + count) AND 5` for `head + count` = 0, 1, 2, 3, 4, 5, which gives the slots **0, 1, 0, 1, 4, 5**. The third and fourth numbers land on top of the first and second, and slots 2 and 3 are never used.

**How to see it:** in LLDB, `breakpoint set -n dequeue -K false`, then `process launch -i FILE` with the six `e` lines and a `d` in FILE, and `x/6dw &slots`:

```text
0x0040203d: 3
0x00402041: 4
0x00402045: 0
0x00402049: 0
0x0040204d: 5
0x00402051: 6
```

Slots 0 and 1 hold 3 and 4 (the first two numbers were overwritten), slots 2 and 3 were never written (still 0), and `count` says 6. (GDB: `break dequeue`, `run < FILE`, `x/6dw &slots`.) The table `0..5 AND 5` is `0 1 0 1 4 5`, which you can also compute by hand or with `python3 -c "print([i & 5 for i in range(6)])"`.

**Fix (either):**
- Keep `SLOTS` a power of two (4, 8, 16, ...); with the mask all ones, the `AND` is correct. This is the easy and fast choice.
- Wrap by comparison, which works for any size: after adding, `if index >= SLOTS then index -= SLOTS` (in `fixed.asm`: `cmp` and `jb`, then `sub`). It costs a compare and a branch instead of one `AND`, and is the right choice when the size cannot be a power of two. `fixed.asm` passes the same test as the original, compared with `model.py` (an independent Python model with capacity 6).

**Lesson:** a trick is correct under **conditions**, and the conditions belong in the code as a comment, a constant check, or a test. `ring.asm` says "must be a power of two for the AND trick"; this program deleted that sentence. Also notice that nothing crashed and nothing printed an error: a data-structure bug often shows up only as *wrong data*, so it is found by tests that compare against an independent model, like the 5,000-command random test of Chapter 15.
