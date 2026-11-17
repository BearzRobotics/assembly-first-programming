# Chapter 1, exercise 4: system calls

`strace ./hello-secret guess` shows (besides 35 other lines on this machine, made by the process start-up and the dynamic loader: `execve`, `brk`, `mmap`, `openat` of `ld.so.cache` and `libc.so.6`, and so on) exactly **one** `write`, to file descriptor **1** (standard output), of 21 bytes: `write(1, "The door stays shut.\n", 21) = 21`. There is **no** `socket` or `connect` call (`grep -c -E 'socket|connect'` on the trace prints 0).

The honest limit of this answer: it is a trace of *one run with one input*. A different input could in principle take a different path; here the disassembly (exercise 5 and §1.8) shows there are only three paths, and `strace` of the usage path and of the opens path show the same absence of sockets.
