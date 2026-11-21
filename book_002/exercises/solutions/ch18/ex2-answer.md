# Chapter 18, exercise 2: `ledger.pyc`

`python3 pycdump.py out/ledger.pyc` gives the header (magic `2b0e0d0a`, this interpreter; flags 1, a hash of the source, not checked) and the names: the module defines
`LIMIT`, `parse` and `total`, and imports `sys` only under `__main__`. `--consts` shows the constants: `LIMIT` is 500, the strings `__main__`, `,` and `-`, and the module's
docstring (docstrings survive compilation: `python3 -OO` would remove them). `--dis parse` shows `split`, an unpack into `name, amount`, `int(amount)` and a tuple.

Behavior: the program reads lines `NAME AMOUNT` from standard input, adds the amounts, and prints the total and the comma-separated names of lines whose amount is **above** 500
(`COMPARE_OP >` in `total`), or `-` if none. `printf 'ann 100\nbob 700\n' | python3 out/ledger.pyc` prints `800 bob`; `printf 'ann 500\n' | python3 out/ledger.pyc` prints `500 -`
(500 is not above the limit).
