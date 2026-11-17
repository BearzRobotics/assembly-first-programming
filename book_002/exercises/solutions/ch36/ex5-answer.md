# Chapter 36, exercise 5 — implement from the specification only (milestone M5)

`implementer/fmtnum_clone.c`, with the log `implementer-log.tsv` (rows I01-I11). The implementer's first version compiled and passed the 45 vectors. The reviewer's copy check flagged it (31.2 %, a 90-token run in the option parsing); the first version is kept as `implementer/fmtnum_clone_round1.c` so that you can see what was flagged.
The second version builds the option parser from a table (rule F11 only) and splits the main loop into functions; it differs from the original in text and structure and behaves the same. The fact that the first version resembled the original is the useful lesson: an implementer who knows the original writes it again.
The final clone is 1,957 tokens (copycheck's count) against the original's 1,511, no shared run longer than 28 tokens.
