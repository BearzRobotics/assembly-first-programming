# Solution — 06-off-by-one  (SPOILER)

**Symptom:** exit status 137, not 71. (137 − 71 = 66.)

**Root cause:** the loop ends with `cmp ecx, 6` / `jbe` ("below or equal"), so it repeats while the index is 0…**6**: seven iterations for six scores. The seventh reads `[scores + 6]`, which is the byte *after* the array, here the `B` (ASCII 66) of `"Brannoc"`. 71 + 66 = 137.

In LLDB: `breakpoint set -f broken.asm -l 16` (the `movzx`), `breakpoint modify -i 6 1` to skip the first six hits, `run`, and `p/d $rcx` shows 6, an index that does not exist. `x/7cb &name` shows `Brannoc`, the data that sits after `scores` and whose first byte, `B`, gets added. (GDB: `break`, `ignore 1 5`, `continue`, `info registers rcx`.)

**Fix:** `jb` instead of `jbe` (repeat while index *< 6*).

**Lesson:** off-by-one errors live at the boundaries. Check the first and last iteration by hand. Nothing stops a program from reading past the end of an array, as we saw in Chapter 2: the CPU does not know where your array ends.
