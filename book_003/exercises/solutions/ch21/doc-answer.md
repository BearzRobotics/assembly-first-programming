# Exercise 21.7: what does `wc -L` do with a tab?

`info coreutils 'wc invocation'` says `-L` "print only the length of the longest line"; the display-width convention is the
POSIX/GNU one: a tab advances to **the next multiple of 8** columns. Experiment: `printf 'a\tb\n\tx\n12345678\tz\n' | wc -L` prints 17: the third line is
eight characters (column 8), a tab to column 16, and the `z` makes 17. `zu wc -L` implements the same rule (and counts only
printable ASCII bytes; in a UTF-8 locale GNU wc counts display width, which is exercise 21.4's caution). `check_ch21.py` runs both.
