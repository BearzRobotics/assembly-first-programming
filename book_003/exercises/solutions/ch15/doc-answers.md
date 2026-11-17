# Documentation exercise: pidfd_open(2)

`man 2 pidfd_open`: the descriptor refers to a process; it "can be monitored using poll(2), select(2) and epoll(7). When the
process that it refers to terminates, these interfaces indicate the file descriptor as readable." `doc_pidfd.zig` checks it:
not readable right after the fork, readable once the child has exited, **still readable until the parent has waited**
(the zombie remains), and a `pidfd_send_signal` after the child has been reaped fails with `ESRCH` instead of signalling
whatever process now has that number. That last property is why the supervisor signals by pidfd.
