# Exercise 5: the `R` command

`ex5-reverse.patch` changes `src/framed.zig`: one new arm in `handle`, which copies the argument reversed into a
temporary buffer and replies with it. Apply it to a copy of the chapter (`patch -p1 < ex5-reverse.patch`), rebuild,
and `znet frame 127.0.0.1 PORT R abc` prints `<- ok cba`. `check_ch13.py` does exactly that in a temporary directory.
The empty argument works too (the loop does nothing and the reply has no data). The reply buffer needs no change: a reply
is never longer than the request.
