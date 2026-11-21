# Chapter 30, exercise 4: another writer

Three new scenarios (in `check_ch30.py`, appended to the ones of `zpkcases.py`): `Z9` a file given as `sub/dir/a.txt` (the archive stores the last component, `a.txt`), `Z10` two empty files with `-2`, `Z11` `ZPK_MTIME=0`. The real writer, `zpkw_clean.c` and `cand-c.py` **agree on all three**, which is
what the specification (Chapter 24's table) says they must.

The fourth scenario of the checker, `Z12`, is `ZPK_MTIME=12abc`: the real writer and the C candidate write the time stamp 12 (they read leading digits and stop at the first non-digit, like C's `strtoul`), and the Python candidate writes the default time stamp 1700000000. The
disagreement tells you something about the **specification**, not about the candidates: it says nothing about a value that is not a plain decimal number. It should either define it ("parsed as a C `strtoul` would, truncated to 32 bits") and carry cases for it, or mark it **UNSPECIFIED**
and keep every test away from it. Either is correct; silence is not.
