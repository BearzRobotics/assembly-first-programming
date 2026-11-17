# Challenge: the program that never finishes

**Observations (no source read):**

* `./zig-out/bin/hang` prints nothing and does not end; `timeout 3 ./zig-out/bin/hang` is killed (status 124). CPU use is 0: both threads show
  state `S` (asleep) in `/proc/PID/task/*/stat`.
* `strace -f -p PID` shows two threads, each inside `futex`: one `FUTEX_WAIT, 1` (the main thread, in `Thread.join`: waiting for the worker's
  thread id to clear) and one `FUTEX_WAIT_PRIVATE, 0` (the worker, waiting for a word to change from 0).
* `gdb -p PID`, `thread apply all bt`: main is in `hang.main` → `Thread.join`; the worker is in `hang.worker` → `os.linux.futex_4arg`.
  In the worker's frame, `p seen` = 3 and `p sum` = 60.

**Diagnosis:** the worker has taken three jobs (10 + 20 + 30 = 60) and is waiting for a fourth; the main thread has sent three and is waiting for
the worker to finish. Each side waits for the other: the two disagree about the number of jobs. Only the worker's loop bound
(`seen < 4`) and the producer's three calls say how many there are, and no one checks that they agree.

**Fix:** `challenge-fixed.zig`: the bound is 3. A better fix names the number once (`const jobs = 3`) and uses it on both sides; better still,
the producer sends a "no more jobs" message, so that the worker does not need to know the count.
