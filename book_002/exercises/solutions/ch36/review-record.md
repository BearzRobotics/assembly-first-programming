# Provenance review record (Chapter 36 reference solution)

Reviewer role. Material read: `spec.md`, `provenance.tsv`, `implementer-log.tsv`, `vectors.tsv`, the clone and its first version, `compat-report.md`. The checklist is `kit/review-checklist.md`.

1. **Analyst rows say how each fact was obtained.** All 45 rows are black-box experiments with their command (arguments and input); `evidence.py` re-runs them and `check_ch36.py` confirms the log is what they produce today. Yes.
2. **Every spec rule cites evidence; every experiment is used.** `kit/review_provenance.py`: 14 rules, 45 experiments, all cited. Yes. (Rule F14 rests on two experiments, E41 and E42, and says "observed, not understood".)
3. **The implementer's sources are only the spec and the vectors.** 11 rows: sources `spec.md`, `vectors.tsv`, `copycheck report`, `differential report`. Yes, as far as a log can show. A log is what people write down.
4. **Questions from implementer to analyst were answered in the spec.** There were none in the reference run: the clone compiled and passed the 45 vectors the first time. See the disclosure below before you read that as a good sign.
5. **Copy check.** First version against the original's source: 31.2 %, longest shared run 90 tokens, in the option parsing: flagged. After the option parsing and the main loop were rewritten from rule F11 as a table-driven parser: 14.9 %, longest run 28 tokens (the usage string and the signature of a helper): no mechanical sign of copying. The tool also gives 100 % for the original with its variables renamed, so renaming alone does not hide a copy.
6. **Differential test on inputs the vectors did not contain.** 240000 random lines and 400 random argument lists: 0 differences (`compat-report.md`). Caveat: the generator was written by someone who knew the experiments.
7. **What the process does not guarantee.** See the disclosure.

## Disclosure (read this before you trust the result)
**The analyst, the implementer and the author of the original program are the same person here.** The original was written first, for this book; the experiments were run afterwards against the stripped binary and the specification was written from them; the clone was written from the specification.
That is a demonstration of the *procedure and its mechanical checks*, not an independent clean-room reimplementation: the implementer knew how the original worked, and the first version's copy-check result (31.2 %) is evidence of exactly that, since the option parsing repeated the original's shape from memory.
The rewrite made the text different; it did not make the implementer ignorant. In a real project the people are different, the implementer never sees the original's code or disassembly, and the review compares logs with what was handed over. A clean-room process is also not a guarantee of legal compliance: that depends on the jurisdiction, the licence, and facts a script cannot check (Chapter 27 and Chapter 31 discuss what a procedure can and cannot establish).
