# Chapter 8, exercise 1: the hidden control

**Answer.** `TALLY_AUDIT`. When it is set (to anything), `tally` writes one more line to **standard error**: `audit: read N, skipped M`, where N is the number of score lines it parsed and M the number of lines it could not parse.

**Evidence, without running the program** (commands run from `chapters/08-static-analysis`):

1. `python3 -I imports.py out/tally-stripped` lists `getenv` under *environment*: the program reads at least one environment variable.
2. `strings -a out/tally-stripped | grep -n TALLY` finds `TALLY_AUDIT`, and the next string is `audit: read %d, skipped %d`. A string that looks like a variable name, next to a message with two numbers, is the variable and what it enables.
3. The decompiler agrees: `./gh.sh run tally-stripped ReDecompile 0x1012f4 | grep -E 'getenv|fprintf'` shows `getenv("TALLY_AUDIT")` and a `fprintf` to `stderr`.

`check_ch08.py` runs the program with and without the variable and checks that the extra line appears only with it, and only on standard error.
