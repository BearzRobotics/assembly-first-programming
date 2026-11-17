# Chapter 30, exercise 5: fuzz version 1

`python3 fuzz.py --impl impl/tabfmt_v1.py` finds two kinds of crash (the original has none):

| crash | smallest input | arguments | status of version 1 | the original |
|---|---|---|---|---|
| `UnicodeDecodeError` | the single byte `\xff` on standard input | none | 1, traceback | prints `\xff` and a newline, status 0 |
| `ValueError` | empty standard input | `-w abc` | 1, traceback | status 0 (it reads `abc` as 0) |

Both are implementation bugs, not specification gaps: a program must not end with a traceback on the user's input, whatever the specification says.
The first follows from decoding (version 1's specification says "characters"); the second from `int()` on text that is not a number (the original uses `atoi`; version 2 reports `bad width`, deviation D1).
