# Chapter 28, exercise 4: an edge nobody specified

`python3 -I compat.py --edge candidates/clean/zpkw_clean.c` passes 18 of 18. `python3 -I compat.py --edge challenge/cand-c.py` passes 13 of 18 and fails on
`ZPK_MTIME=''`, `'abc'`, `'12abc'`, `'-1'` and `' 7'` (it passes `'4294967296'`, where both write zero).

What the real writer does: it parses the variable like C's `strtoul(value, NULL, 10)` and keeps the low 32 bits. `''` and `'abc'` give 0 (nothing parsed),
`'12abc'` gives 12 (the leading digits), `' 7'` gives 7 (leading white space is skipped), `'-1'` gives 4294967295 (a negative number wraps), and
`'4294967296'` gives 0 (parsed as 2^32, then truncated to 32 bits). The Python candidate accepts only a string made of digits, otherwise uses the default.

So the specification would have to say how the variable is parsed (as `strtoul` base 10 truncated to 32 bits), or say explicitly that anything other than a
plain decimal number is **unspecified** (and then no test may depend on it). Whether to reproduce the quirk is a *decision* with a reason, recorded in the
specification and, if the implementation chooses not to, in the list of deviations (Chapter 31). Note what the exercise shows about independence: two
independent implementations *disagree* on exactly the inputs nobody observed, and the one that agrees on all of them (`zpkw_clean.c`) did so by choosing the
same library function. "Agrees with the original on every input" is not an achievable goal without the specification having decided the odd inputs.
