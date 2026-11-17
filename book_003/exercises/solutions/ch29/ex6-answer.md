# Exercise 6: minimizing a failing input

`python3 -I ddmin.py big_input.txt` shrinks the 258-byte input to 2 bytes in 12 test runs:

```text
minimal: 2 bytes: b'%7'
```

`crashy` expands `%N` for a digit N from a table of four names and does not check that N is less than 4; `%7` is the smallest input that
asks for entry 7. The other `%` escapes in the big input (digits 0 to 3) are legal, so removing them keeps the failure and ddmin does.
