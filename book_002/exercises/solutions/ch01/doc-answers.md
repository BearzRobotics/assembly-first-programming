# Chapter 1, documentation exercise: `strings`

From `man strings` / the binutils manual (GNU strings 2.46 here):

- **(a)** default minimum length: **4** ("If not specified a default minimum length of 4 is used"). Set it with `-n min-len`.
- **(b)** `-t radix` prints each string's offset in the file (`o`, `x` or `d`); `-o` is like `-t o`.
- **(c)** `-a`/`--all` scans the whole file, whatever sections it has; `-d`/`--data` prints only strings from initialized, loaded data sections (less garbage, but it relies on the BFD library to parse the file). Which one is the default depends on how `strings` was configured.

Experiment: a file containing `abc\0abcd\0` gives only `abcd` with the default, and both `abc` and `abcd` with `-n 3`. Why it matters: a 3-byte string (a short error code, a two-letter command, a 3-letter file extension) is invisible to a default `strings` run, and so is any string that has been split, encoded or stored as wide characters (`-e l` for UTF-16). *Absence from the `strings` output is weak evidence of absence from the program.*
