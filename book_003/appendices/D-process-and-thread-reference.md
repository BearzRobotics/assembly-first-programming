# Appendix D — Process and Thread Reference

What the kernel calls a process and a thread, how one becomes another with `clone`, the signals and scheduling constants, and where to look at all of it in `/proc`. Official sources: `man 2 clone`, `man 2 execve`, `man 7 signal`, `man 7 sched`, `man 5 proc`, `man 7 credentials`. The constants are read from this machine's headers by `samples/hdrconst.py` (a C program compiled and run by the test, so macros and enum members are both evaluated). The teaching chapter is [Chapter 5](../chapters/05-processes-and-threads/README.md); the supervisor that uses most of this is [Chapter 15](../chapters/15-services-and-process-supervision/README.md), and signals between processes are in [Chapter 14](../chapters/14-interprocess-communication/README.md).

<!-- diagrams: 1 -->

## D.1 One kernel object, two names

Linux has one kind of schedulable thing, the *task*. A "process" is a task that shares nothing with its parent after `fork`; a "thread" is a task created with `clone` flags that share the address space, descriptor table, signal handlers and thread group:

```text
  fork()      clone(0 + SIGCHLD)                 : own address space (copy-on-write), own fd table, own pid
  new thread  clone(CLONE_VM | CLONE_FS | CLONE_FILES | CLONE_SIGHAND | CLONE_THREAD | ...)
                  ├─ same tgid (what getpid() returns), different tid (what gettid() returns)
                  └─ shares memory: a write by one thread is seen by all
  pid  = thread-group id of the main thread        /proc/PID/task/TID/   one directory per thread
```

<!-- run: python3 -I samples/hdrconst.py -x sched.h CLONE_VM CLONE_FS CLONE_FILES CLONE_SIGHAND CLONE_THREAD CLONE_NEWNS CLONE_NEWPID CLONE_NEWUSER -->
```text
CLONE_VM 0x100
CLONE_FS 0x200
CLONE_FILES 0x400
CLONE_SIGHAND 0x800
CLONE_THREAD 0x10000
CLONE_NEWNS 0x20000
CLONE_NEWPID 0x20000000
CLONE_NEWUSER 0x10000000
```

## D.2 Signals (x86-64 numbering)

<!-- run: python3 -I samples/hdrconst.py signal.h SIGHUP SIGINT SIGQUIT SIGILL SIGABRT SIGBUS SIGFPE SIGKILL SIGUSR1 SIGSEGV SIGUSR2 SIGPIPE SIGALRM SIGTERM SIGCHLD SIGCONT SIGSTOP -->
```text
SIGHUP 1
SIGINT 2
SIGQUIT 3
SIGILL 4
SIGABRT 6
SIGBUS 7
SIGFPE 8
SIGKILL 9
SIGUSR1 10
SIGSEGV 11
SIGUSR2 12
SIGPIPE 13
SIGALRM 14
SIGTERM 15
SIGCHLD 17
SIGCONT 18
SIGSTOP 19
```

`SIGKILL` and `SIGSTOP` cannot be caught, blocked or ignored (`sigaction` refuses them with `EINVAL`: [Chapter 5](../chapters/05-processes-and-threads/README.md)). Default actions: terminate (`HUP INT PIPE TERM USR1 USR2 ALRM`), terminate with a core dump (`QUIT ILL ABRT BUS FPE SEGV`), ignore (`CHLD`), continue (`CONT`), stop (`STOP`). A fault in the program (`SEGV`, `BUS`, `FPE`, `ILL`) is delivered to the thread that faulted, with the faulting address in `siginfo`.

## D.3 Scheduling and limits

<!-- run: python3 -I samples/hdrconst.py sched.h SCHED_OTHER SCHED_FIFO SCHED_RR SCHED_BATCH SCHED_IDLE SCHED_DEADLINE -->
```text
SCHED_OTHER 0
SCHED_FIFO 1
SCHED_RR 2
SCHED_BATCH 3
SCHED_IDLE 5
SCHED_DEADLINE 6
```

| Fact | Where verified |
|---|---|
| ordinary tasks use `SCHED_OTHER` with a nice value −20..19 | `man 7 sched` (not re-run) |
| real-time policies (`FIFO`, `RR`) need privilege or an rlimit: an unprivileged `sched_setscheduler` fails with `EPERM` | [Chapter 5](../chapters/05-processes-and-threads/README.md), `sched_demo`, run unprivileged |
| `RLIMIT_STACK` default 8 MiB, `RLIMIT_NOFILE` varies | `ulimit -a` (machine-dependent: not pinned) |

## D.4 Where to look: `/proc`

<!-- run: sh -c 'cut -d: -f1 /proc/self/status | head -9 | tr "\n" " "; echo; echo "stat fields: $(awk "{print NF}" /proc/self/stat)"; ls /proc/self/task | wc -l' -->
```text
Name Umask State Tgid Ngid Pid PPid TracerPid Uid 
stat fields: 52
1
```

| File | Content |
|---|---|
| `/proc/PID/status` | readable summary: `Name`, `State`, `Tgid`, `Pid`, `PPid`, `Uid`, `Threads`, signal masks (`SigBlk`, `SigIgn`, `SigCgt`) |
| `/proc/PID/stat` | one line, space-separated (52 fields on this kernel; the first field is the pid, the second the command in parentheses, which may contain spaces: parse from the *last* `)`) |
| `/proc/PID/task/TID/children` | the task's children (used by the launcher of Chapter 5) |
| `/proc/PID/fd/`, `/proc/PID/maps` | open descriptors; the address-space map ([Appendix E](E-virtual-memory-reference.md)) |
| `pidfd_open(pid)` | a descriptor for one process, race-free signalling and `poll` for exit ([Chapter 15](../chapters/15-services-and-process-supervision/README.md)) |

## D.5 Zig spellings (0.17.1)

`std.Thread.spawn(.{}, fn, .{args})` and `.join()`; `std.atomic.Value(T)` (`load`, `fetchAdd`, `cmpxchgStrong`); `std.Io.Mutex` needs an `Io`, so low-level code builds a lock on `linux.futex_4arg` / `futex_3arg`. `fork`, `execve`, `wait4`, `pipe2` are `std.os.linux.*` (not in `std.posix`); a forked child must use only system calls, because the Zig runtime's state is not reset. See [Appendix B](B-zig-systems-programming-reference.md).
