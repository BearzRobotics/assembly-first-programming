# Chapter 29, exercise 2: break the spec

`ex2-break.py` replaces the model's R14 so that a suffix of size plus one is an error (status 36) instead of the whole file. **Under `speccheck.py --model` exactly one case fails: C43** (`-r -21` on the 20-byte file). The hand-picked cases cover the
boundary only once, so only one case sees the change; and `speccheck.py --random` finds a disagreement with the real tool on its 265th generated line (seed 1): `file size=1 args=['--range', '100-', '-r', '-2']`, where the file has one byte, the suffix is 2 (size plus one),
and the broken model says "error" while the real tool writes the file. Moral: boundary cases need **one case per side of each boundary** (here 20, 21, 22), and a random test with numbers drawn *around the size of the file* finds in a few hundred lines what a human might not think of.
