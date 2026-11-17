# Exercise 4 — predict, then check

`ex4-pairs.c` is one consumer, built once against each header (`TAB_DEL` is `tab_del`, or `tab_remove` for 2.0) and run against each library directory. It prints the statistics structure next to a guard word. `check_ch23.py` builds all sixteen combinations and compares the result with this table:

| built against \ run with | 1.0 | 1.1 | 1.2 | 2.0 |
|---|---|---|---|---|
| **1.0** | ok | ok | wrong | refused |
| **1.1** | ok | ok | wrong | refused |
| **1.2** | wrong | wrong | ok | refused |
| **2.0** | refused | refused | refused | ok |

Reading it:

- **ok**: the program's output equals what it prints against its own library.
- **refused**: the loader rejects the program before `main` (a 1.x program wants `libtab.so.1`, which the 2.0 directory does not contain; a 2.0 program wants `libtab.so.2`, which none of the others contains). The soname does what it is for.
- **wrong**, *the dangerous cells*: nothing complains, the program runs and the numbers are wrong. Built against 1.0 or 1.1 (32-bit `tab_stats`) and run with 1.2: the library writes 16 bytes into an 8-byte structure and overwrites the guard (`bytes 0`, `guard 0x8`). Built against 1.2 (64-bit `tab_stats`) and run with 1.0 or 1.1: the library writes only 8 bytes and the program reads them as one 64-bit number (`entries 34359738369`).
- The **1.0 and 1.1 rows are identical**, which is what "compatible" means: a program built against 1.0 does not care which of 1.0 and 1.1 it gets. The same holds for the columns.

The three cells that matter in practice are the ones in the 1.2 column and row: 1.2 is the release that should never have been published under the soname `libtab.so.1`. `abicheck.py v1_1 v1_2` exits with status 1.
