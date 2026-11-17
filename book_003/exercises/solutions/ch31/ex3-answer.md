# Exercise 3: which bytes separate words

`python3 ex3_whitespace.py`:

```text
GNU wc (C locale): [9, 10, 11, 12, 13, 32, 160]
specification   : [9, 10, 11, 12, 13, 32]
only GNU        : [160]
```

GNU `wc` in the C locale also treats byte 160 (0xA0, a non-breaking space in Latin-1) as white space. The specification does
not, so a file with a 0xA0 byte between two letters has 2 words for GNU `wc` and 1 for `zwc`. The first version of the
acceptance suite had a case with all 256 byte values and the coreutils implementation failed it (7 words against 10): that is
how the difference was found, and why the shipped `zwc` cases for binary data compare only lines and bytes. Decision to record
in the project's notes: either the specification adopts GNU's behaviour (and says so) or it keeps its own and the suite has a
case for it. This chapter keeps its own, because `isspace` in the C locale is the documented set.
