# Chapter 30, exercise 3: name the status

| | statement | status | why |
|---|---|---|---|
| (a) | the `Range:` line comes right after `Host:` | INCIDENTAL (R10) | seen in every http case; no client depends on header order |
| (b) | `-r 0-9` sends `bytes=0-9` | OBSERVED (R1, R2) | cases C01 and the others; this is the rule an implementer must get right |
| (c) | a user header named `range:` in lower case replaces the generated one | **ASSUMED** in version 1 (R11): no case. It is a question, and it can be answered: `-r 1-2 -H 'range: bytes=7-8'` sends exactly one Range line, `range: bytes=7-8`, and so does `RANGE:`. Version 1.1 marks R11 OBSERVED with two new cases |
| (d) | `file://` ranges with 25-digit numbers give status 33 | UNSPECIFIED (R18): seen on two inputs, not a promise, and skipped by the random tests |
| (e) | `-r 5abc` sends `bytes=5-` | INCIDENTAL (R21): observed, but the dropping of "abc" is an accident of how the number is read, not something a program should depend on |
| (f) | the help text lists `-r, --range <range>` | DOCUMENTED (R7): `curl --help all` prints it; the cases confirm that both spellings do the same |

An ASSUMED rule is a to-do list for the analyst: row (c) is the best example, because the experiment that settles it takes ten seconds.
