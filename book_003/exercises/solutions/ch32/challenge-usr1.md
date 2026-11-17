# Independent challenge: reopen the log on SIGUSR1

`python3 challenge_accept.py`:

```text
unpatched supervisor, new scenario : FAIL (as it must)
patched supervisor, new scenario   : pass
patched supervisor, old scenarios  : 17 of 17 pass
```

`challenge-usr1.patch` adds `SIGUSR1` to the signals read from the signalfd and a `reopenLog` function that opens the log path
again (append, create), swaps the file descriptor, closes the old one and writes `SIGUSR1: log reopened` into the new file. The
unpatched supervisor dies of the default action of `SIGUSR1` (terminate), which is how the new scenario fails it. Notes:
a service's output goes through the supervisor (it reads a pipe and writes the log itself), so reopening one descriptor is enough:
no service has the log open. Had the services written to the log directly, reopening would not have been enough.
