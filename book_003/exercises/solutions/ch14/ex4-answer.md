# Exercise 4: how full can a queue get

`ex4_mqfull.zig` opens a queue with `attr = NULL` (the system defaults), sends 1-byte messages in non-blocking mode until
`EAGAIN`, and compares the count with `/proc/sys/fs/mqueue/msg_max`: both are **10** on this Ubuntu machine. Without
`O_NONBLOCK` the 11th send would sleep until a message was received. The two limits (`msg_max`, `msgsize_max`) and the
per-user byte quota (`RLIMIT_MSGQUEUE`) are in `man 7 mq_overview`.
