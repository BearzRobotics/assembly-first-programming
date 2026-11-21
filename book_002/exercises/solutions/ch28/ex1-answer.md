# Chapter 28, exercise 1: fix the log

`python3 -I provlog.py out/prov-bad/log.jsonl audit` prints two violations:

- **Record 3, "the implementer read a spec nobody reviewed".** The analyst promoted `spec.md` (record 2) but no reviewer record names that hash,
  so the implementer was given an unreviewed document. The cure is *order*: promote, review, and only then let the implementer read.
- **Record 4, "the implementer read a decompilation".** The implementer opened `zpkw.decomp.c` "just to check the CRC". This is the one that ends a
  clean-room claim for *that* implementer: the log cannot make the read un-happen. The cure is a new implementer (or discarding that implementation
  and starting again from the specification), and the CRC question goes back to the analyst, who answers it in the specification.

`ex1-fixed-log.sh DIR` builds the log of the **second attempt**: observe, promote, review, the new implementer reads the spec, writes the code.
What was **removed**: the read of the decompilation (and, with it, the implementation that read had touched). What was **added**: the reviewer's
record (4) *before* the implementer's first record. The audit then prints `audit: 5 records, no violations`; `verify` says OK for all five.
Note what an audit cannot say: that the *first* implementer is clean (they are not), or that nobody peeked without a record.
