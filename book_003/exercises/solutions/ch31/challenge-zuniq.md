# Independent challenge: zuniq

The fifth utility, with the same process as the four: a specification, a model (`uniq_model.py`), acceptance cases and random
cases (`challenge_accept.py`), the implementation (`src/zuniq.zig`, 130 lines, reusing `cli.zig`) and an independent
implementation to cross-check (`alt/zuniq`, GNU `uniq` behind the same wrapper).

```text
python3 challenge_accept.py                  21 of 21 (reference)
python3 challenge_accept.py --bin alt        coreutils agrees on every case
python3 challenge_accept.py --random 300     300 of 300, for the reference and for coreutils
```

One case was removed from the first draft: with two operands GNU `uniq` treats the second as the *output file*, the
specification (and `zuniq`) calls it a usage error. Two implementations disagreeing on an input is how an unspecified corner
shows up; the cure is to write the corner into the specification or to leave it out of the tests, and say which.
