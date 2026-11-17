# Exercise 2: a sharper case for broken/zwc

`python3 ex2_case.py`:

```text
reference        pass
coreutils (alt)  pass
broken           FAIL: standard output differs
cases of the shipped suite that catch broken/zwc: ['zwc ws']
```

The shipped suite catches the "only a space ends a word" bug with exactly one of its 24 `zwc` cases, the file that contains
`\v`, `\f` and `\r`. (A file with a tab would also have caught it, but it is the `ws` case that does.) The new case `zwc` with
standard input `a<TAB>b\n` expects `1 2 4` and the broken program prints `1 1 4`. The lesson: a suite is only as good as the
bugs its cases can tell apart; when you find a bug your suite missed, add the case that would have found it.
