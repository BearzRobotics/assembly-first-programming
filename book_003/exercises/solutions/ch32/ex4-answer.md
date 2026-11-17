# Exercise 4: from a death to a log line

`python3 ex4_strace.py` (strace of the supervisor and its child, `wait4` and `write` calls):

```text
wait4 calls: 2
first : wait4(-1, [exited 0], WNOHANG, NULL) = <the service's pid>
second: = -1 ECHILD
```

One service exits. The kernel sends `SIGCHLD`; the signalfd becomes readable; `reapChildren` calls `wait4(-1, ..., WNOHANG)`:
the first call returns the pid (and the supervisor writes the log line for that service), the second asks again and gets `ECHILD`,
"no children left", which ends the loop. With two or more children still alive the second call would return 0 ("nobody has
ended yet"). Either way, the number of `wait4` calls is the number of ended children plus one.
