# Solution — 16-column-out-of-step  (SPOILER)

**Symptom:** no crash and no error message. After the three-character session `a 100 8 5 1`, `a 250 12 12 2`, `a 7 9 3 3`, `x 0`, `p`, the listing shows

```text
0: xp 7 hp 5/9 level 3
1: xp 250 hp 12/12 level 2
```

Character 0 is the one that was last (xp 7, hp_max 9, level 3), but its hit points are **5**, which were the removed character's. The right answer is `hp 3/9`. A later `h` (heal) makes it worse: the health of one character is now attached to the name of another.

**Root cause:** the party is stored as columns, so one character is spread over four arrays, and removing a character means changing **every** array. `remove_character` moves the last character into the hole with one load and one store *per column*. In `broken.asm` the three lines that move `hp_cur` are missing: `xp_col`, `hpmax_col`, and `level_col` were updated and `hpcur_col` was not. A structure of arrays has no single object that says "these four values belong together". The only thing that keeps the columns in step is that **every operation touches all of them the same way**.

**How to see it:** stop in `remove_character` and look at the three columns that hold what you gave `a`, before and after (GDB: `break remove_character`, `run < FILE`, `x/3dh &hpcur_col`, `x/3dh &hpmax_col`, `x/3dw &xp_col`, then `finish` and the same three commands):

```text
before:                      after:
hpcur_col  5 12 3            5 12 3      <- unchanged: character 0 should now have 3
hpmax_col  8 12 9            9 12 9      <- moved
xp_col     100 250 7         7 250 7     <- moved
```

(Count is 2 afterwards; the third slot is stale data past the end, which is fine.) Three columns changed and one did not.

**Fix:** add the missing three lines (`fixed.asm`). Then compare with the Python model, which stores the party as a list of dictionaries and so cannot have this bug: `printf 'a 100 8 5 1\na 250 12 12 2\na 7 9 3 3\nx 0\np\n' | ./fixed | diff - <(printf ... | python3 -I ../../../chapters/16-data-oriented-design/model_columns.py)`.

**Lesson:** the price of columns is that you must update all of them, everywhere a character is added, removed, or moved. Two habits make that safe. Put every such change in **one** function (`add_character`, `remove_character`) and never write a column from anywhere else; and test against a model that stores whole characters, because a short listing can look plausible. This is also why a test with a single character never finds the bug: with one character, the moved character *is* the removed one.
