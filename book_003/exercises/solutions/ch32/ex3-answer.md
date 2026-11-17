# Exercise 3: the shutdown bug the suite found

`python3 ex3_shutdown_bug.py`:

```text
zsup as shipped : FAIL: the supervisor did not exit after the stop signal
zsup with patch : pass
```

The scenario `stop-during-backoff` sends SIGTERM while a service is waiting out a 1500 ms backoff. Chapter 15's `shutdownDone`
looks for the newest service that is not stopped, calls `beginStop` on it, and returns `false` ("not done yet") in the belief that
a SIGTERM is on its way and an exit event will wake the loop. For a service in backoff nothing was sent: `beginStop` just marks
it `stopped`. No event follows, the loop sits in `epoll_wait` with no timeout for ever, and `zsup` hangs although it has nothing left
to stop. The fix (`zsup-shutdown-fix.patch`, 18 changed lines) loops: a service that was only waiting is stopped on the spot and the next
one is looked at. Chapter 15 is not changed by this project; the patch is for it.
The reference `minisup` was first written with the same mistake (it was derived from `zsup`), and the same scenario found it there.
