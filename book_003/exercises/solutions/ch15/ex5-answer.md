# Exercise 5: the zombie

`ex5_zombie.zig`: the child exits at once; 200 ms later `/proc/PID/stat` says state `Z`. The kernel keeps a small record
(pid, exit status, resource use) until the parent calls `wait`: that record is the zombie, and it is the only way the parent
can learn how the child ended. After `wait4` the record is gone. A supervisor that forgets `wait4` leaks one process-table
entry per exit; one that waits for the wrong pid, or only on SIGCHLD without a `WNOHANG` loop (Chapter 14), leaks them too.
