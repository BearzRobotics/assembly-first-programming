# Exercise 3: reading a core dump of a program that is only asleep

`./core.sh` starts `stall block` (it reads standard input, which nobody writes), takes a core with `gdb -p PID -ex "gcore FILE"`, kills the
process, and reads the core file in a fresh gdb:

```text
#0 os.linux.x86_64.syscall3
#1 os.linux.read
#2 stall.main
#3 start.posixCallMainAndExit
#4 start._start
```

The program was blocked in the `read` system call (frame 1 is Zig's wrapper, frame 0 is the `syscall` instruction), called from `main`.
Nothing here says *which* file descriptor: that is in `rdi` of frame 0 (0, standard input). The core file keeps the memory and the registers
of the moment it was taken, not the file descriptor table: for that, `/proc/PID/fd` has to be read before the process dies.
