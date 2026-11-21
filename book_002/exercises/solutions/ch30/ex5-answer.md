# Chapter 30, exercise 5: a protocol case

`ex5-kvp-cases.jsonl` has the two cases (add them to `cases/kvp.jsonl` or run them with `python3 -I kvpcases.py ex5-kvp-cases.jsonl` from the chapter directory):

- **K13, LIST with two keys**: after `SET a 1`, `SET b 2` and `LIST`, the reply is `LISTING` (0x84) with count 2 and the keys in the order they were set (`00 02 01 'a' 01 'b'`); after `DEL a` the next `LIST` has count 1 and holds `b`.
- **K14, sequence numbers**: requests carrying sequence 255, 0, 1 and 254 are answered with the same numbers: **there is no wrap rule to find**, because the server only echoes; the case pins the echo (rule K10) at the edges of the byte.

Both servers (the C one of Chapter 25 and the Python one) pass both cases, so there is no disagreement to resolve: the specification may state the order of `LIST` (set order) as OBSERVED on two independent implementations, which is a stronger statement than one implementation alone.
