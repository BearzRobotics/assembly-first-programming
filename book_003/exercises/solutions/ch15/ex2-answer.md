# Exercise 2: stop the whole process group

The supervisor puts each service in its own process group (`setpgid(0, 0)` in the child) and sends SIGTERM to the service
**process** through its pidfd. A service that starts helpers (`forker.sh` starts `sleep 31337`) leaves them behind when
only the leader is stopped: they are orphaned, re-parented, and keep running. `ex2-group.patch` sends the signals with
`kill(-pid, sig)` instead (a negative pid means the process group whose id is pid), so every member gets them.
`check_ch15.py` shows both: the grandchild survives with the unpatched supervisor and is gone with the patch.
The price: `kill(-pid)` goes by number, so it gives up the guarantee of a pidfd that the target cannot be a stranger
which reused the pid. (A reuse window is tiny here, because the supervisor holds the zombie until it has reaped it, but it
is a trade, and the chapter says what is traded.) A cgroup would be the complete answer (it also catches helpers that
call `setsid`), and is what systemd uses.
