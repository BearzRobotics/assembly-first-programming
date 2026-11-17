# Exercise 4: what GNU head does that the specification leaves out

`./ex4_gnu_head.sh`:

```text
--- head -n -2 f (all but the last 2 lines)
l1
l2
l3
--- head -c -12 f (all but the last 12 bytes)
l1

--- head -n 1 - - < f (a second - after a regular file on standard input)
==> standard input <==
l1

==> standard input <==
l2
```

1. A negative count means "all but the last N" in GNU `head`; `zhead` rejects it as an invalid number. The specification says
   negative counts are not specified, so neither answer is wrong.
2. The same for bytes.
3. When standard input is a regular file, GNU `head` leaves the file offset just after what it printed, so a second `-` continues
   where the first stopped. A pipe cannot do that. `zhead` reads in 64 KiB chunks, so its second `-` finds the input at its end.
   The specification says the second `-` is not specified; the random tests avoid it for `zhead`.
