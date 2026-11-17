# Exercise 6: the smallest crash

Version 1 crashes when a record's length byte promises bytes that are not there. It needs the count byte, at least one record and the length byte: two bytes, `01 NN` with `NN` from 1 to 255, for example `0101`. With a count of zero or without a length byte it never reaches the missing check: every input of zero or one byte is accepted or rejected cleanly (the checker runs all 257). `fuzznotes v1 --hex 0101` stops with `panic: ... out of bounds` (killed by `SIGABRT`); `fuzznotes v2 --hex 0101` prints `error: Truncated`.
