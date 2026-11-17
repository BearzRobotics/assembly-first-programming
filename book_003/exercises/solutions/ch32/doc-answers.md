# Documentation exercise: the signal mask survives execve

`signal(7)`: *"A child created via fork(2) inherits a copy of its parent's signal mask; the signal mask is preserved across
execve(2)."* The supervisor blocks `SIGCHLD`, `SIGTERM`, `SIGINT` and `SIGHUP` to read them from a signalfd, so every service it
starts would inherit that mask unless the child clears it between `fork` and `execve`. `./doc_sigmask.sh` reads
`/proc/PID/status` of a `sleep` the supervisor started:

```text
minisup         service blocks: 0000000000000000
minisup-nomask  service blocks: 0000000000014003
```

`0x14003` is bits 0, 1, 14 and 16: signals 1 (HUP), 2 (INT), 15 (TERM), 17 (CHLD). In the second build the service *cannot be
stopped* by `SIGTERM`: the supervisor waits `stop_timeout_ms` and kills it with `SIGKILL`. A shell script as a service hides the
bug, because `/bin/sh` (dash) clears the mask itself at start-up: the first version of the acceptance suite passed the broken
build for exactly that reason, and the scenario `sigterm-reaches-service` uses `/bin/sleep` to catch it.
