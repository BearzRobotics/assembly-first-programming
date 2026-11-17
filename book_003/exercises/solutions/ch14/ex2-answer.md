# Exercise 2: three stages, and the pipe end nobody closed

`pipeline printf 'b\na\nb\n' -- sort -- uniq -c` prints `      1 a` and `      2 b`.

The bug: `ex2-leaky.patch` removes the loop in which the parent closes its own copies of the pipe ends. Everything else is
the same, and the command **hangs** (`timeout 2` exits with status 124). Why: `sort` ends only when it reads end of file,
and end of file arrives only when **every** descriptor for the pipe's write end is closed. The parent still holds the write
end of the first pipe; the parent is waiting for `sort`, `sort` is waiting for the parent. The children inherited the
other pipes' ends too, but those are marked close-on-exec (`pipe2(O_CLOEXEC)`) and vanish at `execve`; the parent never
execs. Rule: after every `fork`, each process closes the pipe ends it does not use. `check_ch14.py` applies the patch to a
copy, builds it and confirms the hang.
