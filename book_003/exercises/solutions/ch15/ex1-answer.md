# Exercise 1: how did it end?

`ex1_childstat.zig`: `fork`, `execve`, then `wait4`, and the status word is decoded with `WIFEXITED`/`WEXITSTATUS` and
`WIFSIGNALED`/`WTERMSIG`. `ex1_childstat /bin/sh -c 'exit 7'` prints `exited with status 7`; `... 'kill -9 $$'` prints
`killed by signal 9`. A shell reports the second case as 137 (128 + 9) because *it* converts a signal death into an exit
status; the kernel does not: the two cases are different bits of the status word. A supervisor must tell them apart, because
`exit(1)` and `SIGSEGV` call for different log lines and sometimes for different restart policies.
