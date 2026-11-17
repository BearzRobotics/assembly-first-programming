# Documentation exercise: option permutation

`./doc_getopt.sh`. `man 3 getopt` (glibc): by default the options and the operands may be mixed ("permutation": the options move
to the front); *"If the first character of optstring is '+' or the environment variable POSIXLY_CORRECT is set, then option
processing stops as soon as a nonoption argument is encountered."* The special argument `--` ends option scanning in every mode.

```text
--- cat a.txt -n                      numbered: -n is an option although it follows the file
--- POSIXLY_CORRECT=1 cat a.txt -n    cat: -n: No such file or directory
--- zcat a.txt -n                     numbered
--- POSIXLY_CORRECT=1 zcat a.txt -n   numbered (zcat ignores POSIXLY_CORRECT)
```

`zcat`'s parser permutes like GNU's default and has no POSIX mode; the man page of `zcat` says "Options may follow file names".
To follow POSIX the parser would check one environment variable and set `only_operands` at the first operand (two lines in
`cli.Parser.next`).
