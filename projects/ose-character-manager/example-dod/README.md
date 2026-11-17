# example-dod: the character manager, fully data-oriented

The worked solution to the final challenge of Chapter 26: take the finished program (`../ch26-final`, a **hybrid**: columns in memory, records at the edges) and remove the records altogether. Same behavior, byte for byte (the same tests pass), including the Chapter 17 name index and the `x` command; different shape.

```console
$ make && make test          # build, then run every check (see "How it was checked")
$ ./character               # the same menu and manual page as ch26-final
```

## The rule

**No 52-byte character record exists anywhere, and no function takes a record pointer.** A character is an **index**. A *party* is seven vecs (`lib/party.inc`: xp, hp_max, hp_cur, name, class, level, scores). Everything that holds characters is a party: the party, the **graveyard** (the undo stack), the party being built while a file loads, and the two constant parties in `.data` (`seed_party`, the four starting characters; `default_party`, what a new character starts as), whose vec descriptors point at constant tables, one per column. (`character.inc` is still included, but only for `NAME_MAX` and `ABILITY_COUNT`.)

## What changed from `ch26-final`

| Function | Hybrid (`ch26-final`) | Fully columnar (`example-dod`) |
|---|---|---|
| `show_sheet` | `(record*)` | `(party*, index)`: one column read per field |
| `edit_score`, `roll_scores` | `(record*)`, then `store_current` scatters | `(party*, index)`: write the scores column in place |
| `edit_name` | `(record*)` | `(party*, index)`: `read_name` fills a stack buffer, `store_name` writes the name column |
| `add_character` | build a record from `new_template`, edit it, `party_push` | `read_name`, then `cols_append_from(party, default_party, 0)`, then `store_name` |
| undo stack | `vec` of 56-byte entries (record + index) | `grave` (a party) + `grave_from` (a vec of 4-byte indexes) |
| `remove_character` | `party_get` into an entry, `vec_push`, `party_remove` | `cols_append_from(grave, party, i)`, push the index, `party_remove` |
| `undo_remove` | `vec_pop` the entry, `party_insert` | `cols_insert_from(party, i, grave, last)`, then `cols_pop` |
| `load_current` / `store_current` | gather / scatter around menu options 1 to 3 | deleted (`has_current` only tests that the party is not empty) |
| `serialize_party` | `party_get` into `sv_rec` per character | `elem_ptr` per key: the key table row names the column and the offset inside the element |
| `store_field`, `finish_record` | write into `ps_rec`; `vec_push` it; `party_from_records` at the end | write into the **last element** of `ps_new` (a new party being filled in place); `finish_record` only checks |
| `[character]` line | zero `ps_rec` | `cols_append_from(ps_new, default_party, 0)` |
| `load_path` (accepted) | `party_from_records`, `vec_free(ps_vec)`, copy descriptors | free the old party, copy `ps_new`'s seven descriptors |
| `check_party` (debug) | `party_get` into `dc_rec` | `elem_ptr` per field |
| `key_table` | record offset | column offset **and** offset inside the element |
| name index (`index.inc`, Chapter 17) | the same file | **the same file, unchanged**: the index stores a hash and a row number and reads the name column (`party.name`) to confirm a match, so it never knew about records |
| `load_path` and the index | `index_build` the new party's index beside the old one, then `index_swap_in` | the same two calls: the new party's seven descriptors and its index are swapped in together, or neither |
| rename (menu 3) | gathers the record, `hash_fnv1a_fold` the old name from it | `index_hash_row(current)` hashes the old name straight from the name column, then `hmap_remove` and `index_add_row` |

New code: `columns.inc` (`elem_ptr`, `cols_append_from`, `cols_insert_from`, `cols_pop`: 131 lines). The index needs no new code here: `index.inc` is the same 351 lines in both programs. That is the data-oriented design paying for itself: a structure that holds *row numbers* does not care whether a row is part of a record or of seven columns.

## What got simpler

- No gather and scatter. Nothing can forget a `store_current`, and nothing can edit a copy that is then thrown away.
- No second representation to keep in step: the 52-byte record, its `.fill` padding, `newchar`, the 56-byte undo entry, `ps_rec`, `sv_rec`, `dc_rec`, `cur_rec` are all gone.
- Loading builds the party where it will live; there is no intermediate vec of records and no conversion pass.
- The graveyard is *the same kind of thing* as the party, so moving a character between them is one helper.

## What got harder, or worse

- More code, not less: `character.asm` is 1,118 lines against 1,012, `persist.inc` 927 against 917, `debugcheck.inc` 184 against 163, plus the 131 lines of `columns.inc`. Every function that used to read `[r14 + character.level]` now asks for a column's element first.
- Every operation that changes the *set* of characters must touch all seven columns, and the helpers (`cols_*`, `party_*`) are the only safe way. Forgetting one column is the bug of `debugging/broken/16-column-out-of-step`; the debug build's invariant check ("the party's columns have different lengths") exists for it.
- The name is a 33-byte element (length byte plus 32 characters), so "the name" is an address inside a column, valid only until the next call that can grow that column. Code must ask again; it cannot hold on to it.
- Out-of-memory handling is more involved: a push touches seven vecs, so the helpers undo the earlier columns when a later one fails.
- The graveyard costs seven pages and one more for the index vec, where the hybrid's undo stack used one. In a session that adds, removes, and undoes one character, `strace` counted **23** `mmap` calls (all unmapped again) against **16** for `ch26-final`. Binary size (`size`): text 12,569 bytes against 11,942.
- Nothing here was measured for speed. The program's operations are per character on tiny parties, so there is nothing to win; the exercise is about the design, as Chapter 16 §16.7 says.

## How it was checked

Run `make test` here. It builds `character`, `character_debug`, and the four test-only builds (`character_corrupt`, `character_columnbug`, `character_indexbug`, `character_leak`), then runs the **same** tests as `ch26-final`, unchanged: the 33 session tests in `tests/` (byte-identical output, normal and debug builds; their `.out` files are `ch26-final`'s), the random-session fuzz test against the Python model, the index fuzz test (`fuzz_index.py`: the same sessions as Chapter 16's linear search, `x` consistent after every command, the planted bug caught), the save/load corpus, the checks of the debug build's invariants, the manual page check (`../docs/check_docs.py example-dod`), and the audit (command line, ABI, leaks by address, hostile input, the memory tour). Only the memory tour changed, because the layout facts did: `tour/memmap.py` and `tests/check_tour.py` now describe the graveyard (seven columns and an index vec) instead of 56-byte undo entries.
