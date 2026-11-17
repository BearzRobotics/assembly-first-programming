# Chapter 12, exercise 1 - a graph by hand

`./cfg.py out/flow 0x4012f0 0x40131b` (`first_negative`):

```
4012f0..4012f2   jle  -> 401315, 4012f4      guard: n <= 0 skips the loop
4012f4..4012f7   mov  -> 401300              i = 0 (falls into the loop head)
401300..401304   js   -> 40131a, 401306      LOOP HEAD: v[i] < 0 ? leave with i
401306..40130d   jne  -> 401300, 40130f      i++; i != n ? BACK EDGE to 401300 : leave
40130f..401314   ret  -> (returns)           "not found": return -1
401315..401315   mov  -> 40131a              (also reached from the guard)
40131a..40131a   ret  -> (returns)
blocks 7, edges 8, decisions 3, cyclomatic complexity 4
```

```text
   entry --> [4012f0: n <= 0 ?] --yes--> [401315: eax = -1] --> [40131a: ret]
                  | no                                              ^
                  v                                                 | (found: eax = i)
             [4012f4: i = 0] --> [401300: v[i] < 0 ?] ------yes----+
                                     ^        | no
                                     |        v
                                     +--yes--[401306: i++, i != n ?] --no--> [40130f: eax = -1; ret]
                                                (back edge to 401300)
```

Loop head `401300`, back edge `401306 -> 401300`. Decisions: the guard, the sign test, the loop condition = 3, so complexity 3 + 1 = 4. (The textbook E - B + 2 gives 3 here because the graph has two `ret` blocks; with several exits, count decisions.)
