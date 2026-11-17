# Documentation exercise: what does the pipe man page promise about write sizes?

Question: `man 7 pipe`, section "Pipe capacity" and "I/O on pipes": what is `PIPE_BUF`, what does it guarantee for `write`, how large is a pipe, and what happens to a write that does not fit?

Answers, each checked by `check_ch27.py`:

1. `getconf PIPE_BUF /` prints `4096` on Linux. POSIX only promises at least 512; Linux gives 4096 (one page on x86-64).
2. Writes of at most `PIPE_BUF` bytes are **atomic**: they are never interleaved with another process's writes. With `O_NONBLOCK` such a write either transfers all bytes or fails with `EAGAIN`: it is never short. `shortio` shows it: with 100 bytes free, a write of 4096 gives `error.WouldBlock`.
3. A larger write may be short (non-blocking) and may be interleaved. `shortio` shows it: with one buffer free, a write of 5000 returns 4096.
4. The default capacity is 65,536 bytes (16 pages): `fcntl(fd, F_GETPIPE_SZ)` returns it, `F_SETPIPE_SZ` changes it up to `/proc/sys/fs/pipe-max-size`.
5. Conclusion for programs: never assume `write` moved everything. Loop on the return value, and treat `EINTR` and (on non-blocking descriptors) `EAGAIN` as "try again after waiting".
