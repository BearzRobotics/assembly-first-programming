# Chapter 36, exercise 3 — the specification and the vectors (milestone M3)

`spec.md` (rules F1-F14, each citing its experiments, with "Not tested" at the end) and `vectors.tsv` (the 45 experiments in full: arguments as a JSON list, input, output, exit status; escapes `\n \t \r \\`). The rules say what the program **does**, not how: for example rule F6 states the rounding as digit examination
(more than half, exactly half, less than half) and gives the tie-to-even outcome with examples, but says nothing about how to implement it. The vectors are evidence, not tests of a design. `kit/review_provenance.py` checks that each rule cites existing experiments and that all experiments are used.
