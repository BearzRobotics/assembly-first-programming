# Chapter 27, exercise 5: the state graph

`python3 flatgraph.py` runs `states.gdb` for nine inputs (empty, a letter, a digit, mixed, a long digit string, a space, `!`). The edges seen are
`0->1 1->2 1->8 2->3 2->4 3->6 4->5 4->8 5->6 6->7 7->1`; the state **9 is never reached**. The loop is 1 -> 2 -> (3 | 4 -> 5) -> 6 -> 7 -> 1: test the character, classify it (digit: 3, else letter test 4 -> 5), cap the total (6), move on (7). Exits: 1 -> 8 at the end of the string, 4 -> 8 at a character that is neither digit nor letter. State 9 is the dead branch of the opaque predicate `c*(c+1) % 2 == 0` (always true). The same program on 50 inputs prints the same as `plain` (`check_ch27.py`). Limit: the trace shows only what the inputs reached; the proof that 9 is dead is the arithmetic.
