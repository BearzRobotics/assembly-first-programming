# Exercise 3: passing a descriptor between unrelated processes

`ex3_recv.zig PATH` listens on a UNIX socket and prints `listening`; `ex3_send.zig PATH FILE` opens FILE, connects to PATH
and sends the descriptor with `fdpass.sendFd` (the same `sendmsg` with an `SCM_RIGHTS` control message as in the chapter).
The receiver reads the file through the descriptor it got: `received a descriptor from an unrelated process; the file says: ...`.
No `fork` is involved: the processes share no descriptors; the kernel installs a new descriptor in the receiver that refers
to the sender's open file. The receiver does not need to know the file's name, or even have permission to open it.
