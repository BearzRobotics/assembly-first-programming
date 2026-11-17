# Chapter 19, guided exercise 5: draw the pool (SPOILER)

Input (`ex5-draw.in`): four allocations (`n 10`, `n 20`, `n 30`, `n 40`), `f 1 1`, `f 3 1`, `n 50`, `f 0 1`, then `p`.

```text
after the four n:    slots [10][20][30][40]     gens 1 1 1 1      free: (none)
after f 1 1:         slots [10][ . ][30][40]    gens 1 2 1 1      free: 1 -> end
after f 3 1:         slots [10][ . ][30][ . ]   gens 1 2 1 2      free: 3 -> 1 -> end
after n 50:          slots [10][ . ][30][50]    gens 1 2 1 3      free: 1 -> end      (took slot 3, the HEAD: handle 3:3)
after f 0 1:         slots [ . ][ . ][30][50]   gens 2 2 1 3      free: 0 -> 1 -> end
```

The last allocation took slot **3**, not slot 1, even though slot 1 was freed first: the free list is a **stack** (last freed, first reused). The new handle is `3:3`, not `3:1`: the generation went 1 (in use), 2 (freed), 3 (in use again). A program holding the old handle `3:1` is told "stale" instead of being given 50.

The driver's own output (`ex5-draw.expected`, compared by `check_ch19.py`) is
`slots: [.][.][30][50]`, `gens: 2 2 1 3`, `free: 0 -> 1 -> end`, and `2 in use of 4 slots, mmap calls 2`.
