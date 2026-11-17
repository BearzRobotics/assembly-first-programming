# Exercise 2: three services die at once

`python3 ex2_burst.py`:

```text
killed-by-signal lines: 3
services reported: ['a', 'b', 'c']
```

All three are reported. Signals do not queue: if three children end before the supervisor reads its signalfd, the kernel delivers
**one** `SIGCHLD`. That is why `reapChildren` loops on `wait4(-1, ..., WNOHANG)` until it returns 0 or `ECHILD`, and why a
supervisor that reaps one child per signal would leave zombies behind and believe two services were still running.
