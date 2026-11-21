# Chapter 29, exercise 3: edit after review

Appending a line to `out/project/spec/range-spec-v0.md` after the signature changes the file's hash, so the promotion (record 6) and the review (record 7) name a document that no longer exists.
`airlock.py export` prints `NOT exported spec/range-spec-v0.md (promoted=False, reviewed=False; ...)` and sends nothing; `review.py` fails on "provenance" (records 6, 7 and 8 are `CHANGED`) and on "spec files".

Two ways back, the second being the right habit:

1. **Restore** the file from the draft that was promoted (`analysis/drafts/range-spec-v0.md` is still the original): the hash matches the records again, and export sends the file.
2. **Supersede, never edit.** A changed specification is a **new file** (`range-spec-v0.1.md`, a copy of the draft with the change made *in the analysis room*): lint, promote, sign, export. The old file stays in `spec/` untouched, because
   the log refers to it by hash; an implementer who read it before has a record of what they read; the new version is read, and logged, afterwards. A specification directory is an append-only history.
Both are exercised by `check_ch29.py`.
