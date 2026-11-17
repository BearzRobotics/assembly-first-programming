# Chapter 17, exercise 5: names are not case sensitive (SPOILER)

Two places must change, and they must change **together**:

1. the **hash**: `hash_fnv1a_fold` instead of `hash_fnv1a` (four calls in `words.asm`: the lookup, the insert, and the two in `delete_word`), so that `Apple` and `aPPLE` get the same hash and therefore the same home slot;
2. the **comparison** in `words_eq`, which must also ignore the case of `A` to `Z`.

Change only the hash and `aPPLE` walks to the right slot, the stored hash matches, and `words_eq` says "different": the key is never found (and `p aPPLE 2` adds a second row). Change only the comparison and the two spellings hash to different slots: the walk for one never visits the slot of the other, so again nothing is found. A hash table is only correct when **equal keys have equal hashes**.

The careless fold is `or 0x20` on every byte. It maps `E` to `e` as wanted, but also `[` (0x5b) to `{` (0x7b), so `e[m` and `E{M` would become the same key. Only the 26 bytes from `A` to `Z` may be folded: that is what `hash_fnv1a_fold` and the party's own compare do, and what `ex5-words-nocase.asm` does (`check_ch17.py` tests `e[m` against `E{M`).
