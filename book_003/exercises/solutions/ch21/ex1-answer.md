# Exercise 21.1: who stops reading?

`strace -f -e trace=read zu head -n 3 big1.txt` (a 2,288,890-byte file of 200,000 short lines) shows **one** `read(3, ..., 65536)` and then
the program exits: `head` took the first three lines out of the first 64 KiB chunk and stopped. `zu cat big1.txt` makes
ceil(size / 65536) data reads plus the final read that returns 0; so does `zu tail -n 3`, because the last lines can only be known at the end.

The rule: a utility reads only as far as its answer needs. That is why `yes | head -n 3` ends: `head` leaves, the pipe's
read end closes, and `yes` is killed by SIGPIPE (exercise 21.5). `check_ch21.py` recomputes the numbers.
