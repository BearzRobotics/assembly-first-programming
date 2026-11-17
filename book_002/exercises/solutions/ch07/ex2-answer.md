# Chapter 7, exercise 2: predict, then run

**Prediction (from the strings and the decompiler):** `-t 2` limits the list to two lines; the header is `best 2 of N scores:`; the comparison function sorts the larger score first. The input has seven lines, but one is a comment (`# a comment line`): `sscanf("%23s %d")` reads `#` as the word and then fails to read a number from `a`, so it returns 1, not 2, and the line is skipped. N is therefore 6.

```text
best 2 of 6 scores:
1. margaret 99
2. grace 97
```

**Check:** `out/tally-stripped -t 2 samples/scores.txt` prints exactly that. (The count of skipped lines is the second number of the `TALLY_AUDIT` line: `TALLY_AUDIT=1 out/tally-stripped -t 2 samples/scores.txt` ends with `audit: read 6, skipped 1`.)
