# Solution — 07-forgot-base  (SPOILER)

**Symptom:** with scores 10, 12, 14, 9, 15, 11, the first three abilities show `+1`. STR 10 should show ` 0` and INT 12 should show ` 0`.

**Root cause:** `modifier_index` is a table *for scores 3 through 18*, so entry 0 belongs to score 3. The correct index is `score - 3`. The broken program uses the score itself as the index, so it looks up the wrong entry: `modifier_index[10]` is the entry for score 13, which is `+1`. (In either debugger, `x/16db &modifier_index` shows `0 0 0 0 0 0 1 1 1 1 2 2 2 2 2 2`; element 10 is `2`.)

**Second bug in the same line of thinking:** the table has only 16 entries (indices 0–15) but the broken bounds check allows scores up to 18, so index 16 to 18 reads *past the end of the table*. With a score of 18 the program printed `CHA modifier ` followed by two junk bytes (`\0` and `0xc8`): whatever happened to sit in memory after the table.

**Fix:** subtract the base (`sub eax, MIN_SCORE`) *before* both the bounds check and the lookup. Then one unsigned compare (`cmp eax, MAX_SCORE - MIN_SCORE` / `ja`) rejects scores below 3 (they wrap to huge unsigned values) and above 18.

**Lesson:** an array's first element is index 0, whatever it *means* to the program. When the meaning starts elsewhere (here, at 3), convert at one place and check bounds against the converted index. An off-by-the-base error is the same family as an off-by-one: the data is wrong, but nothing crashes.
