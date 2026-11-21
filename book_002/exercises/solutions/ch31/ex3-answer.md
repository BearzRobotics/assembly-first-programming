# Chapter 31, exercise 3: minimise a big case

`python3 ddmin.py < out/big.in` (version 1 against the original, no arguments) reduces the 300-line table (5,491 bytes) to **one byte**, `\x00`.
`mkbig.py` hid one NUL byte in line 217; every other line is ordinary. The original ends a line's content at a NUL byte (R9), so a line that
starts with NUL is blank and prints as an empty line; version 1 prints the NUL.

The reduction is only as good as its predicate: it keeps any input on which the two programs differ. Here only one feature was planted, so
the minimum is the feature. In real files, minimise, name the difference you are after, and minimise again with a predicate that tests *that*.
