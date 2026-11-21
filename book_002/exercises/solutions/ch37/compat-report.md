# Compatibility report: fmtnum_clone vs fmtnum (Chapter 37 reference solution)

Tester role. Original: the stripped `out/fmtnum` (GCC 15.2.0 -O1). Clone: `implementer/fmtnum_clone.c` built with `gcc -O1 -Wall -Werror`. Everything below is reproduced by `check_ch37.py`.

| Test | Size | Result |
|---|---|---|
| The analyst's vectors (E01-E45 in `vectors.tsv`) | 45 vectors | 0 differences (stdout and exit status) |
| Random lines (seed 36), 12 option sets, 20,000 lines each | 240000 random lines | 0 differences (stdout and exit status) |
| Random argument lists, including malformed ones, run with two input lines | 400 random argument lists | 0 differences (stdout, **complete** stderr, exit status) |

The random lines are not uniform: about half are plausible numbers (0 to 31 digits, optional sign, optional fraction of 0 to 31 digits, some with an underscore), a fifth are built to be ties and carries, the rest are blanks and carriage returns,
invalid junk (including non-ASCII bytes), and the edges of the limits (150 to 199 leading zeros, 253 to 300-character lines for the 255-character pieces of rule F13). The generator knows the edges because the experiments found them: **a difference outside what the experiments suggested would
only be found by chance**, and this test cannot prove there is none.

Deviations: none found. Not compared: timing and speed; inputs larger than a few megabytes; NUL bytes; read errors; a CR in the middle of a line; locale settings (the original was not observed under other locales; the clone ignores them).

What would have to change if a difference appeared: the failing input and the original's output go to the analyst, who writes a new rule or corrects one in `spec.md` (with the experiment), and only then does the implementer change the code. The implementer does not run the original.
