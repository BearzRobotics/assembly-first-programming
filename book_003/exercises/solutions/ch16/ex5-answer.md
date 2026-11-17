# Exercise 5 — `isProtective`

`ex5_test.zig`: a protective MBR has the signature, exactly one non-empty entry, and that entry has type `0xEE`. The tests cover
the lone `0xEE`, an ordinary table, `0xEE` plus another entry (a *hybrid* MBR, which exists but is not protective), and a missing
signature. Run: `zig test --dep parts -Mroot=ex5_test.zig -Mparts=../../../chapters/16-understanding-the-boot-process/src/parts.zig`
("All 4 tests passed.").
