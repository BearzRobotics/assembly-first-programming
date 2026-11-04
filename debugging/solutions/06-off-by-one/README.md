# Solution — 06-off-by-one  (SPOILER)

**Symptom:** exit status 137, not 71. (137 − 71 = 66.)

**Root cause:** the loop ends with `cmp ecx, 6` / `jbe` ("below or equal"), so it repeats while the index is 0…**6**: seven iterations for six scores. The seventh reads `[scores + 6]`, which is the byte *after* the array, here the `B` (ASCII 66) of `"Brannoc"`. 71 + 66 = 137.

In GDB: break on the `movzx`, `ignore 1 5` to skip six hits, `continue`, and `info registers rcx` shows `rcx = 6`, an index that does not exist. `x/7cb &name` shows the `B` that gets added.

**Fix:** `jb` instead of `jbe` (repeat while index *< 6*).

**Lesson:** off-by-one errors live at the boundaries. Check the first and last iteration by hand. Nothing stops a program from reading past the end of an array, as we saw in Chapter 2: the CPU does not know where your array ends.
