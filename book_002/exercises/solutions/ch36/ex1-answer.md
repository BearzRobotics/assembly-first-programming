# Chapter 36, exercise 1 — define the boundary (milestone M1)

Scope statement for the reference project:
- **Reproduced:** the observable behaviour of `fmtnum` as a filter: standard input lines in, standard output lines out, the exit status, the messages and the stream they go to, for the options `-s -d -p -w -n -z -h --`.
- **Not reproduced:** speed, memory use, the exact internal structure, behaviour under other locales or after a read error, anything that needs the original's internals. Not claimed: that the clone is identical in cases nobody tried.
- **Success means:** the 45 vectors, the differential test and the argument-list test show no differences, the provenance review passes, and the report says what was not compared.
- **Allowed sources by role:** analyst: the binary as a black box (running it, nothing else); implementer: `spec.md` and `vectors.tsv`; tester: both programs; reviewer: the logs.
- **Excluded for everyone but the author of the original:** its source code. Here the analyst is its author, which `review-record.md` discloses.
A boundary that cannot be tested ("it should behave like the original") is not a boundary; this one names the interface and the evidence.
