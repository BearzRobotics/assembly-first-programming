# Exercise 3: reload changes a limit without a restart

Start `stubborn` with `stop_timeout_ms = 5000`, then change the file to `stop_timeout_ms = 200` and `zsupctl reload`:
the service keeps running with the **same pid** (`status -v`), because only `command` forces a restart
(`Spec.needsRestart`), and the new timeout applies to the next stop: `zsupctl stop stubborn` is followed by the
SIGKILL after about 200 ms, not 5 s. `check_ch15.py` runs it and compares the pids.
