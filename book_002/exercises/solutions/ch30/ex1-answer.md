# Chapter 30, exercise 1: a rule and a case

Observed with the recording server (and re-derived by `check_ch30.py`):

- `-r 1-2 --range 4-6` sends `Range: bytes=4-6`; `--range 4-6 -r 1-2` sends `Range: bytes=1-2`. **The last one given wins, whichever spelling it uses.**

The rule to add to version 1 is a **refinement of R6**, not a new number (R6 says "if `-r` is given more than once, only the last is used"): *R6 also covers the long spelling: `-r` and `--range` are one option and only the last of either is used.* A new row is
equally fine; call it R27 and say `OBSERVED`, cases C64 and C65:

```
C64|R6,R7|http|20|["-r","1-2","--range","4-6"]|
C65|R6,R7|http|20|["--range","4-6","-r","1-2"]|
```

`range_model.py` already handles it (`parse_cli` treats both spellings as a range and `predict_http` uses the last), and `speccheck.py --model` passes for the two cases, as does the program. `--coverage` then lists C64 and C65 under R6 and R7.
