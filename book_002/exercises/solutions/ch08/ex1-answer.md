# Chapter 8, exercise 1: the first comparison

Run `./gdbb.sh gdb/s2-compare.gdb out/tally-stripped -q ../07-static-analysis/samples/scores.txt` (the breakpoint is at file address `0x12e9`, the comparison function Chapter 7 found with `callback_arg.py`).

**Answer.** The first comparison is `by_score(grace 97, linus 78)` and it returns **-19**: `[rsi+0x18] - [rdi+0x18]` is `78 - 97`. The function sorts higher scores first, so a negative result means "the first argument comes after the second". (Which two records are compared first is a property of the C library's merge sort, not of the program: the point of the exercise is that the *arguments* are visible, whatever calls the function.)
