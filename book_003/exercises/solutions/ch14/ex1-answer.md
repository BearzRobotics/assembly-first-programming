# Exercise 1: a bigger pipe

`ex1_pipesz.zig`: `fcntl(fd, F_SETPIPE_SZ, 1 MiB)` (command 1031) returns the new capacity; the program then fills the
non-blocking pipe with 4096-byte writes until `EAGAIN`. Result on the machine that wrote this chapter:
`default 65536, requested 1048576, now 1048576, filled 1048576`. An unprivileged process may ask for up to
`/proc/sys/fs/pipe-max-size` (1,048,576 here); above that `fcntl` fails with `EPERM`. `man 7 pipe` also says the kernel
limits the total pipe memory an unprivileged user can have (`pipe-user-pages-soft`), so a large request can be refused or
silently reduced when many big pipes already exist. `check_ch14.py` accepts any run where the program's "now" equals what
it filled, and requires 1 MiB when `pipe-max-size` allows it.
