# Exercise 5: bisect with the bug in another place

`BUG_AT=5 ./bisect_demo.sh` makes commit 5 the first bad one:

```text
commits: 12; newest passes the test: no
commits tested by the bisect: 4
first bad commit: step 05: write the README
```

`git bisect` halves the range each time: with 12 commits it needs 3 or 4 tests, never more than ceil(log2 12) = 4. `BUG_AT=12` (only the
newest commit is bad) needed 3. The search found "step 05: write the README", a commit whose message has nothing to do with the loop: the
commit changed more than its message says, which is exactly the kind of thing a bisect is for.
