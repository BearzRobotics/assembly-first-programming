# Exercise 1: exit status or signal?

A process ends in one of two ways: it calls `exit(n)` (the parent sees `WIFEXITED` and `n`), or the kernel ends it with a signal
(the parent sees `WIFSIGNALED` and the signal number). Our launcher keeps the two apart (`Outcome.exited` / `Outcome.signaled`).

A *shell* flattens them: when a child dies by signal `n`, `$?` is `128 + n`. So `launch` and the shell disagree about the same event:

```
$ launch sh -c 'kill -9 $$'                     # the shell itself is killed: signal 9
killed by signal 9
$ launch sh -c 'sh -c "kill -9 \$\$"; echo $?'  # the outer shell reports what it saw: 137 = 128 + 9
| Killed
| 137
exited with status 0
```

(The shell prints `Killed` on its standard error, which `launch` merges into the output. `check_ch05.py` runs both commands and compares.)
