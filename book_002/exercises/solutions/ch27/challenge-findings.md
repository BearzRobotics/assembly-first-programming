# Chapter 27, independent challenge: four candidates

Numbers from `python3 -I similarity.py out/ref/zpkw.decomp.c challenge/cand-*` (8-token windows) and `--functions`. All four pass `compat.py` 12 of 12.

**cand-a.c, independent (false alarm). Confidence: likely.** Overlap 6.7%, no artefacts, shared literal `1700000000`. The overlap is all in `main` (11%): the
sequence `fopen`, `fseek(SEEK_END)`, `ftell`, `fseek(SEEK_SET)`, `malloc`, `fread` and the `if (!fp) { perror; return 1; }` shapes that C makes you write; its helper
functions (the table CRC, the run-length encoder, the writers) are at 0%. The table-driven CRC is the textbook one (RFC 1952), and `1700000000` is the observed default.
Why it is not evidence: every explained overlap has a source outside the program. What I would still ask the author: where they got the `usage:` line (it is observed behaviour).

**cand-b.c, contaminated: a renamed port of the decompilation. Confidence: certain.** Overlap 33.7%, the *same* as the plainly pasted port, because the tokens
ignore names; **zero** decompiler artefacts (every name was changed). `--functions`: `crc_of` 91%, `init_table` 72%, `encode` 72%, the rest 0-10%. The surviving
evidence is structure: `goto`-style labels (`flush_last`, `finish`), the `(long)dst + wpos` casts, `0xff` bounds, the `bits = bits + -1` / `while (bits != 0)` loop in the table set-up: nothing a person writes
from a table of fields. Ask the author where the run-length function came from; the project must discard these three functions and have them rewritten by an
implementer from the specification, and redo the review and the log.

**cand-c.py, independent. Confidence: certain.** Overlap 0.2%, no artefacts. Different language, library CRC (`zlib.crc32`). It differs from the original on unobserved
`ZPK_MTIME` values (exercise 4), which is itself what independence looks like.

**cand-d.c, partly contaminated by leftovers. Confidence: likely.** Overlap only 7.0%, but 12 artefacts in `pack`: the parameters `param_1` and `param_2`, the variable `local_55`,
and a pasted `/* WARNING: Removing unreachable block (ram,0x001012c3) */` comment, which is Ghidra's text for *this very binary*. The algorithm inside `pack` is independent
(0% overlap), so the likeliest story is a person who looked at the decompiler output while writing, typed their own code and kept some names. That is enough to fail the audit
("the implementer read a decompilation") even though the code is not copied: the question is about what was **seen**, not about what was copied. Unexplained: how much more
they remember. Remedy: a new implementer for that part, and the log updated.

The two kinds of evidence: **structure** (b) survives renaming and is found by overlap; **leftovers** (d) are found by artefacts even when overlap is low. Neither alone is enough.
