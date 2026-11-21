# Chapter 29, exercise 1: count the records

`python3 -I ../28-clean-room-principles/provlog.py out/project/provenance.jsonl list` after `story.sh` shows ten records:

| n | role | action | kind | what |
|---|---|---|---|---|
| 1 | analyst | observed | binary | the subject, `analysis/subject/curl` |
| 2 | analyst | observed | transcript | `T1`, nine runs against a recording server |
| 3 | analyst | read | disassembly | the range parser |
| 4 | analyst | wrote | notes | working notes (names and addresses; never promoted) |
| 5 | analyst | read | public-doc | the tool's `--help` text for `-r` |
| 6 | analyst | promoted | spec | `spec/range-spec-v0.md` (written by `airlock.py promote`) |
| 7 | reviewer | reviewed | spec | the same hash (written by `airlock.py sign`) |
| 8 | implementer | read | spec | `spec/range-spec-v0.md` |
| 9 | implementer | read | public-doc | the `--help` text |
| 10 | implementer | wrote | code | `impl/range_impl.py` |

**Required for `review.py` to pass:** 6 and 7 (the specification must have been promoted and reviewed at its current hash, check 4) and every file named by any record must still match (check 2).
Records 1 to 5 are the analyst's own bookkeeping: they are what makes the *evidence* auditable, and the audit does not need them to pass, but a reviewer should. Records 8 to 10 are what the
audit looks at for the implementer (it may read only spec and public-doc, and a spec only after it was promoted and reviewed).
If the reviewer's record (7) is deleted: `review.py` says FAIL on two lines, "audit" (`the implementer read a spec nobody reviewed`) and "spec files" (`promoted=True, reviewed=False`).
