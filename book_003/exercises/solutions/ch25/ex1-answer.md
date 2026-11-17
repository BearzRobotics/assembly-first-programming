# Exercise 1: precedence by hand, then by machine

`1 + 2 * 3 - 4 < 5 && !0` binds, from the loosest operator to the tightest: `&&`, then `<`, then `+` and `-` (left to right), then `*`, then the prefix `!`.

```text
print (and (lt (sub (add 1 (mul 2 3)) 4) 5) (not 0))
```

Check: `zc --ast ex1.tl` prints exactly that line below `main`. Evaluating it: `2*3` = 6, `1+6` = 7, `7-4` = 3, `3 < 5` = 1, `!0` = 1, `1 && 1` = 1, so the program prints `1`.
