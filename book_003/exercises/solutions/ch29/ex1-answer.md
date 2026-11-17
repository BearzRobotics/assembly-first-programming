# Exercise 1: reading a panic

`./run_fault.sh debug overflow` prints

```text
panic: integer overflow
fault.zig:13:14 in add_one
fault.zig:45:62 in main
start.zig:827:30 in callMain
start.zig:248:5 in _start
```

* The panic message is the first line: `integer overflow`.
* The first frame is where the checked operation is: `src/fault.zig` line 13, column 14, in `add_one`; that line is `return x + 1;` and column 14 is the `+`.
* The second frame is the call: line 45 of `main`. The last two frames are Zig's start-up code and are never your bug.
* Why it overflowed: `add_one` takes a `u8`; `main` passed `arg + 248` = 255 (the default `arg` is 7), and 255 + 1 does not fit in 8 bits.
