# Solution — 12-wrong-stride  (SPOILER)

**Symptom:** the first character prints correctly (`Ana: level 1`). The second and third print an empty name and level 0 (`: level 0`). No crash, no error.

**Root cause:** the loop steps from one record to the next by adding **49**: the sum of the field sizes (4 + 2 + 2 + 1 + 32 + 1 + 1 + 6). But the record's real size is **52**: the `alignb 4` at the end of the `struc` adds 3 bytes of padding so that every record in an array starts on a 4-byte boundary. The array puts the records exactly 52 bytes apart, so after the first record the loop is always 3 bytes (then 6) *before* where it thinks it is, and it reads the wrong bytes: the second record's `name_len` is looked up at `party + 49 + 8`, which falls inside the second record's `hp_max` field (a zero), so the "name" has length 0, and the level is read from the unused part of the name field (also zero).

In GDB: `p/x (long)&party` gives the array's address; `find &party, +200, "Bo"` finds the second name at `party + 52 + 9`, which proves the second record starts **52** bytes after the first, not 49.

**Fix:** `add r12, character_size`. The assembler computes the size from the same `struc` that defines the field offsets, so it cannot disagree with them (`fixed.asm`).

**Lesson:** never hard-code a number that the assembler already knows. A record's size is not "the sum of its fields"; it includes padding, and it changes whenever a field is added or reordered. Use `character_size` and `character.field`, and the layout can change without hunting through the code for stale numbers. (If `fixed.asm` still used `49` after someone added a field, the bug would simply return in another form.)
