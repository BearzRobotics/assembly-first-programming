# Exercise 5: the self-pipe trick

`ex5_selfpipe.zig`. The handler is one `write` of one byte; everything else (printing, counting) is in the main loop,
which reads the pipe. A handler runs between two instructions of the interrupted code, possibly in the middle of
`malloc` or `printf`, so it may call only functions the standard marks async-signal-safe (`man 7 signal-safety`);
`write` is on that list, formatted output is not. Three signals spaced 30 ms apart give three lines. If they were sent
back to back they could coalesce into one byte (the lab of section 14.8), which is why a counter in shared memory or a
real-time signal is needed when counting matters.
