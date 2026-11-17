# Exercise 2: what does -O remove?

Counting instructions as the lines of `zc` output that start with four spaces and a letter (directives start with a dot, labels with a dot or a name):

| program | without -O | with -O | removed |
|---|---|---|---|
| `tl/fold.tl` | 53 | 21 | 32 |
| `tl/fib.tl` | 85 | 81 | 4 |

`fold.tl` is full of constants (`2 * 3 + 4`, `1 < 2`, `10 / 2 - 3`), so folding removes most of it. `fib.tl` has no constant expression except `n - 1` and `n - 2`, whose constants cannot fold because `n` is not known: the 4 instructions removed are the unreachable `push 0; ret` that the compiler appends after the function's final `return` (`push 0` is one instruction, `ret` becomes `pop rax; leave; ret`).
