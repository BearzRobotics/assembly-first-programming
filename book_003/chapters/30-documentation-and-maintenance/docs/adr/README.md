# Architecture decision records

One file per decision that is expensive to reverse. A record is never edited after it is accepted; a changed mind is a new record that
supersedes the old one. Format: `NNNN-title.md` with `Status:`, `Date:` and the sections Context, Decision, Consequences
(`tools/adrcheck.py` checks it).

| Record | Status |
|---|---|
| [0001 One library, two front ends](0001-one-library-two-front-ends.md) | Accepted |
| [0002 No allocator and no I/O in the library](0002-no-allocator-no-io-in-the-library.md) | Accepted |
| [0003 Frozen C structures](0003-frozen-c-structures.md) | Accepted |
