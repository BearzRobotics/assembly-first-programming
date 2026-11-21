# Chapter 29, exercise 2: a leak the lint misses

A draft that **passes** `airlock.py lint` and still leaks the structure of the code (`ex2-leak-draft.md` in this directory):

> The routine that handles ranges for the tool first tests a flag byte at offset 0x9b9 of the connection structure; if it is set and the range
> pointer at offset 0x828 is not null, it parses the text with two calls to the same number reader, then compares the two results.

It passes: `0x9b9` and `0x828` are three hex digits, so the six-digit address rule does not fire; there is no instruction, no decompiler name, no internal function name. Yet it
describes the **expression** (a flag, a pointer, two calls, a comparison) and says nothing a user could observe. A reviewer rejects it because *no rule in it is checkable against a
transcript*.

A lint rule that would catch this leak (`ex2-lintrule.py`): `\boffset\s+0x[0-9a-fA-F]+` and `\[\w+\+0x[0-9a-fA-F]+\]`, the language of memory layouts. It triggers twice on the draft.
**False alarms:** on `range-spec-v0.md` none. But on a specification of a *file format* it would fire on every field table that says "offset 0x10": offsets in a file are behaviour, offsets in the program's
memory are expression, and no regular expression knows which is which. The honest design: the lint refuses obvious quotations; the reviewer reads for the rest.
