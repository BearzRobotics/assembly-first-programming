# Chapter 31, exercise 5: the claims of a record

Source: `book_002/chapters/30-building-an-independent-implementation/records/tabfmt-v2.md` (generated; the checker verifies the sentences below).

| statement in the record | would a reviewer accept it as evidence? |
|---|---|
| the sha256 of each file | Yes: it identifies exactly what the record covers; anyone can recompute it. |
| the test results (counts, seeds, commands) | Yes, as far as they can be re-run: the commands are given. They show conformance to the observed behaviour, not legal compliance. |
| the deviations list | Yes: it can be compared with `deviations.md` and the tests. |
| "the reference binary is used only as a black box ... the implementation is written from the specification" | Only as a statement of **procedure**: nothing in the record lets a reviewer confirm it. The record itself says so (see below). |
| "one author wrote the reference, the specification, both implementations and the tests" | This is the honest sentence: it tells the reviewer the independence is not independent evidence. |

The record's own words: "these statements describe the procedure, not independent evidence".

**What I would add before calling it a clean-room record:** who played analyst, implementer and tester (names or roles, separate people); dated logs of what the implementer was given (only the specification); a list of what the implementer was *not* given and a statement signed by the implementer; the answers to the five questions of section 31.2 and the authorization for the observation step; the licence and terms of the original; and, where the original is someone else's product, the opinion of a lawyer on whether the project may proceed. None of these is in Chapter 30's record, because the original there is a program written for the book.
