# Chapter 13, exercise 3: why descriptor 3 came back

`python3 fdtable.py out/demo/fdwalk.trace --steps` shows `close(3)` and, three lines later, `openat -> 3`.

**The kernel always hands out the lowest free descriptor number.** `fdwalk` first opened `/etc/hostname` (3), then closed it, so
3 was free again; the next `open`, of `/etc/passwd`, got 3. The number is the same, the file is not: a descriptor number means
nothing without the history of the calls that created and closed it. The table at the end has 3 = `/etc/passwd` and a surviving duplicate
of the old file at 5 (`dup(3)` happened before the close). `check_ch13.py` checks the order of the calls and the final table.
