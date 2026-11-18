# Chapter 5 — Processes and Threads

<!-- diagrams: 5 -->

**Prerequisites:** [Book 1, Chapter 9](../../../book_001/chapters/09-functions/README.md) (calls and the stack), [Book 1, Chapter 22](../../../book_001/chapters/22-debugging/README.md) (debugging with a debugger and with `strace`), [Book 2, Chapter 13](../../../book_002/chapters/13-system-and-library-interfaces/README.md) (observing the system-call boundary; `/proc`), and Chapters 1 to 4 of this book (what systems programming is, the system-call interface, Zig for systems work, the workshop). Everything here is Zig 0.17.1 on Linux x86-64.

**By the end of this chapter you can:**
- Say what a process is (an address space, a table of open files, one or more threads, an identity) and what the kernel keeps for it.
- Create a process with `fork`, replace its program with `execve`, wait for it with `wait4`, and read how it ended (an exit status or a signal).
- Connect processes with a pipe, and explain why every copy of the write end must be closed.
- Explain zombies, orphans and subreapers by making one of each.
- Start threads, find a data race by measuring it, and fix it with a mutex built from one word and the `futex` system call.
- Build a thread pool on top of that mutex and a condition variable.
- Install a signal handler, block a signal, see it pending, and say what a handler may safely do.
- Read what the kernel says about a process from `/proc`, and write a process-inspection utility.

## 5.1 What a process is

Book 1 and Book 2 treated a running program as something that exists: it has registers, a stack, memory, and it makes system calls. This chapter is about what the *kernel* keeps so that all of that exists, and about the calls that create, connect and end such things.

A **process** is the kernel's unit of ownership. It owns:

```text
   process (pid 4242)
   +--------------------------------------------------------------------+
   |  address space      the memory map: code, data, heap, stack, ...   |  Chapter 6
   |  file descriptors   0 1 2 3 ... : indices into the open-file table |  Chapter 10
   |  identity           pid, parent pid, process group, session, uid   |
   |  signal state       handlers, blocked mask, pending set            |
   |  resource limits    open files, stack size, ...                    |
   |  +----------------+  +----------------+                            |
   |  | thread 4242    |  | thread 4243    |   what the scheduler runs  |
   |  |  registers     |  |  registers     |   (one per CPU at a time)  |
   |  |  own stack     |  |  own stack     |                            |
   |  +----------------+  +----------------+                            |
   +--------------------------------------------------------------------+
```

A **thread** is what the scheduler runs: registers, a stack, a place in the program. Every process has at least one. Threads of one process share the address space and the descriptor table; processes do not (unless they ask to, §5.14). In Linux both are made by the same system call, `clone`, with different flags: `fork` is `clone` with "copy everything", a thread is `clone` with "share everything". The kernel calls both a *task*.

The chapter builds six small programs and a library, all in `src/`:

| Program | Section | What it is |
|---|---|---|
| `launch` | 5.3 to 5.5 | start a program, capture its output, say how it ended (with a deadline) |
| `family` | 5.6 | make a family of processes and look at it at each step |
| `pinspect` | 5.2, 5.6, 5.15 | the process-inspection utility: one process, or the tree under it |
| `pool_demo` | 5.8 to 5.10 | threads, a data race, a futex mutex, a thread pool |
| `sigdemo` | 5.11 | signals |
| `sched_demo` | 5.12 | what a process may learn and change about scheduling |

> **Look it up.** `man 7 credentials` (pids, process groups, sessions), `man 2 clone` (the one call under `fork` and under threads), `man 5 proc` (every file in `/proc/PID/`). The Zig side: the system-call wrappers this chapter uses are in `~/.zvm/0.17.1/lib/std/os/linux.zig` (`fork`, `execve`, `wait4`, `pipe2`, `kill`, `sigaction`, `futex_4arg`). In Zig 0.17.1 `std.posix` has no `fork`, `execve` or `wait`: I looked for them there first and they are not.

### 5.1.1 Raw system calls in Zig 0.17.1

Every call in this chapter goes to `std.os.linux`, and every one of them returns a `usize`. Linux reports an error as a negative number in the same register (a value between -4095 and -1, read as unsigned it is enormous). The wrapper that turns that into a Zig error is the first file of the library:

<!-- listing: src/sys.zig:1-39 -->
```zig
//! Thin helpers over raw Linux system calls (Zig 0.17.1: std.os.linux returns `usize`, an errno is -4095..-1 in disguise).
const std = @import("std");
const linux = std.os.linux;

pub const Error = error{Syscall};

/// The errno of the last failed `check`, per thread. A real library would return it in the error; this keeps the chapter small.
pub threadlocal var last_errno: linux.E = .SUCCESS;

/// Turn a raw return value into a Zig error: values in -4095..-1 are -errno.
pub fn check(rc: usize) Error!usize {
    const e = linux.errno(rc);
    if (e != .SUCCESS) {
        last_errno = e;
        return error.Syscall;
    }
    return rc;
}

pub fn writeAll(fd: i32, bytes: []const u8) Error!void {
    var rest = bytes;
    while (rest.len > 0) {
        const n = try check(linux.write(fd, rest.ptr, rest.len));
        rest = rest[n..];
    }
}

/// Read a whole (small) file into `buf`; returns the part that was filled. Reads of /proc files are done in one `read` call.
pub fn readFile(path: [:0]const u8, buf: []u8) Error![]u8 {
    const fd: i32 = @intCast(try check(linux.openat(linux.AT.FDCWD, path.ptr, .{ .ACCMODE = .RDONLY, .CLOEXEC = true }, 0)));
    defer _ = linux.close(fd);
    var len: usize = 0;
    while (len < buf.len) {
        const n = try check(linux.read(fd, buf[len..].ptr, buf.len - len));
        if (n == 0) break;
        len += n;
    }
    return buf[0..len];
}
```

`check` keeps the errno in a thread-local variable and returns one error value; a real library would carry the errno in the error. I kept it small on purpose: when this chapter says "fails with `ACCES`" the name comes from `@tagName(linux.errno(rc))`.

## 5.2 Looking at a process: `pinspect`

Before creating processes, look at one. The kernel publishes every process as a directory in `/proc`. `pinspect` reads three files from it: `stat` (one line of numbers), `status` (labelled lines) and `fd/` (one entry per open descriptor). The parser has one trap that `proc(5)` warns about: the second field of `stat` is the process name in parentheses, and the name can contain spaces and even parentheses, so the parser looks for the **last** `)`:

<!-- listing: src/procfs.zig:25-64 -->
```zig
/// Parse the one line of /proc/PID/stat. The name is in parentheses and may itself contain spaces and parentheses,
/// so the parser looks for the LAST ")" (proc(5) says to).
pub fn parseStat(line: []const u8) !Stat {
    const open = std.mem.indexOfScalar(u8, line, '(') orelse return error.BadStat;
    const close = std.mem.lastIndexOfScalar(u8, line, ')') orelse return error.BadStat;
    var s: Stat = undefined;
    s.pid = try std.fmt.parseInt(i32, std.mem.trim(u8, line[0..open], " "), 10);
    const nm = line[open + 1 .. close];
    s.comm_len = @min(nm.len, s.comm.len);
    @memcpy(s.comm[0..s.comm_len], nm[0..s.comm_len]);
    // fields after the name, numbered as in proc(5): field 3 is the state
    var f = std.mem.tokenizeScalar(u8, std.mem.trim(u8, line[close + 1 ..], " \n"), ' ');
    var i: usize = 3;
    s.state = 0;
    s.ppid = 0;
    s.pgrp = 0;
    s.session = 0;
    s.num_threads = 0;
    s.start_time_ticks = 0;
    s.vsize = 0;
    s.rss_pages = 0;
    s.minflt = 0;
    s.majflt = 0;
    while (f.next()) |tok| : (i += 1) {
        switch (i) {
            3 => s.state = tok[0],
            4 => s.ppid = try std.fmt.parseInt(i32, tok, 10),
            5 => s.pgrp = try std.fmt.parseInt(i32, tok, 10),
            6 => s.session = try std.fmt.parseInt(i32, tok, 10),
            10 => s.minflt = try std.fmt.parseInt(u64, tok, 10),
            12 => s.majflt = try std.fmt.parseInt(u64, tok, 10),
            20 => s.num_threads = try std.fmt.parseInt(i64, tok, 10),
            22 => s.start_time_ticks = try std.fmt.parseInt(u64, tok, 10),
            23 => s.vsize = try std.fmt.parseInt(u64, tok, 10),
            24 => s.rss_pages = try std.fmt.parseInt(i64, tok, 10),
            else => {},
        }
    }
    return s;
}
```

The test in the same file feeds it a name with a space and a parenthesis in it (`a b) c`). Running the tool on itself:

<!-- expect: ./zig-out/bin/pinspect self | sed -n 1,3p => threads:    1 -->

<!-- run: ./zig-out/bin/pinspect self | sed -n 1,3p -->
```console
$ ./zig-out/bin/pinspect self | sed -n 1,3p
name:       pinspect
state:      R
threads:    1
```

It says `R` (running) because the process is running while it reads its own `stat`. The other lines (virtual size, resident size, context switches, the descriptor count) differ from run to run and from machine to machine, so they are not pinned here. In a terminal on this machine, `open fds` said 4: descriptors 0, 1 and 2, and the directory descriptor that `pinspect` itself opened to count them. That last one is a good reminder that observing a process changes it a little.

## 5.3 Creating a process: `fork`

`fork` makes a copy of the calling process: a new process with a copy of the address space, a copy of the descriptor table, the same program counter. Both processes return from the call. The only difference between the two is the return value: **0 in the child, the child's pid in the parent**.

```text
        before                      fork()                      after
   +-------------+                                  +-------------+   +-------------+
   | parent      |  --------------------------->    | parent      |   | child       |
   | pid 100     |                                  | pid 100     |   | pid 101     |
   | at fork()   |                                  | rax = 101   |   | rax = 0     |
   +-------------+                                  | (child pid) |   | ppid = 100  |
                                                    +-------------+   +-------------+
                                                     same code, same data (copied), same open files
```

The copy is cheap because it is not made: the kernel marks the parent's pages "copy on write" and shares them until one side writes (Chapter 6, §6.9 shows that). The open files are the same open files, not copies: after `fork` parent and child share the *file offset* of every descriptor. That is why two processes writing to the same terminal do not overwrite each other.

The `launch` program is `fork` + `execve` + a pipe + `wait4`. Here is the part around the `fork` (the numbered comments are the steps of the function):

<!-- listing: src/launcher.zig:43-62 -->
```zig
    // 2. a pipe: the child writes into fds[1], we read from fds[0]. CLOEXEC so it does not leak into the program.
    var fds: [2]i32 = undefined;
    _ = try sys.check(linux.pipe2(&fds, .{ .CLOEXEC = true }));
    errdefer {
        _ = linux.close(fds[0]);
        _ = linux.close(fds[1]);
    }

    // 3. fork: from here on there are two processes running this same code; fork returns 0 in the child
    const pid_raw = try sys.check(linux.fork());
    if (pid_raw == 0) {
        // child: make the pipe its standard output and standard error (dup2 clears CLOEXEC on the copy), then become the program
        _ = linux.dup2(fds[1], 1);
        _ = linux.dup2(fds[1], 2);
        _ = linux.execve(argv[0].ptr, @ptrCast(c_argv.ptr), @ptrCast(c_envp.ptr));
        linux.exit_group(127); // execve only returns when it failed; 127 is the shell's "command not found"
    }
    const pid: linux.pid_t = @intCast(pid_raw);
    _ = linux.close(fds[1]); // parent: if we kept the write end open we would never see end-of-file

```

Two things to see in it. The `argv` and `envp` arrays are built **before** the `fork`: the child must not allocate memory or take locks, because in a multithreaded parent another thread might hold the allocator's lock at the instant of the fork, and the child would wait for ever for a thread that does not exist in it. And `execve` only returns when it fails, so what follows it is the error path: exit status 127, the shell's convention for "command not found".

## 5.4 Replacing the program: `execve`

`execve(path, argv, envp)` keeps the process (the pid, the descriptor table, the signal mask) and throws away everything else: the address space is replaced by the new program's, loaded from the file (Chapter 8 builds a loader and shows what that replacement does). Descriptors survive unless they are marked **close-on-exec**; that is why `launch` creates its pipe with `.CLOEXEC = true` and then uses `dup2` to make the copies on descriptors 1 and 2 that the child keeps: `dup2` does not copy the close-on-exec flag.

Running it:

<!-- expect: ./zig-out/bin/launch sh -c 'echo hello; exit 3' => exited with status 3 -->

<!-- run: ./zig-out/bin/launch sh -c 'echo hello; exit 3' -->
```console
$ ./zig-out/bin/launch sh -c 'echo hello; exit 3'
| hello
exited with status 3
```
<!-- run: ./zig-out/bin/launch nosuch -->
```console
$ ./zig-out/bin/launch nosuch
launch: nosuch: not found
```
<!-- run[0]: ./zig-out/bin/launch /no/such/program -->
```console
$ ./zig-out/bin/launch /no/such/program
exited with status 127
```

The last case is worth a second look. `nosuch` is not found by the PATH search, so `launch` says so before forking. `/no/such/program` contains a slash, so there is no search: `launch` forks, `execve` fails inside the child, and the child exits with 127, which the parent reports as it would any other exit status. The two failures are caught at different places.

## 5.5 Waiting and the pipe

A parent collects its child with `wait4`. Until it does, the kernel must keep the child's exit status somewhere: the dead child stays in the process table as a **zombie** (§5.6). `wait4` returns the status in one integer. Its low byte says how the process ended; Zig names the tests (`linux.W.IFEXITED`, `EXITSTATUS`, `TERMSIG`):

```text
   status (an i32 from wait4)
                      bits 15..8              bit 7      bits 6..0
   normal exit:       exit code (0..255)      0          0              <- low 7 bits are 0
   killed by signal:  0                       core?      signal (1..64) <- low 7 bits are the signal
   stopped:           the signal that stopped 0          0x7f           <- low byte is 0x7f
```

The rest of `launch` reads from the pipe until end-of-file or a deadline and then calls `wait4`:

<!-- listing: src/launcher.zig:63-101 -->
```zig
    // 4. read until end-of-file (every holder of the write end is gone: the child exited), or until the deadline
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(gpa);
    const start = sys.nowMs();
    var timed_out = false;
    var chunk: [4096]u8 = undefined;
    while (true) {
        var wait_ms: i32 = -1;
        if (opts.timeout_ms) |limit| {
            const used = sys.nowMs() - start;
            if (used >= limit) {
                timed_out = true;
                break;
            }
            wait_ms = @intCast(limit - used);
        }
        var pfd = [1]linux.pollfd{.{ .fd = fds[0], .events = linux.POLL.IN, .revents = 0 }};
        const ready = try sys.check(linux.poll(&pfd, 1, wait_ms));
        if (ready == 0) continue; // timed out: the check at the top of the loop decides
        const n = try sys.check(linux.read(fds[0], &chunk, chunk.len));
        if (n == 0) break;
        if (out.items.len + n > opts.max_output) return error.OutputTooLarge;
        try out.appendSlice(gpa, chunk[0..n]);
    }
    _ = linux.close(fds[0]);
    if (timed_out) _ = linux.kill(pid, .KILL);

    // 5. collect the exit status (otherwise the child stays a zombie)
    var status: i32 = 0;
    _ = try sys.check(linux.wait4(pid, &status, 0, null));
    const s: u32 = @bitCast(status);
    const outcome: Outcome = if (timed_out)
        .timed_out
    else if (linux.W.IFEXITED(s))
        .{ .exited = linux.W.EXITSTATUS(s) }
    else
        .{ .signaled = @intFromEnum(linux.W.TERMSIG(s)) };
    return .{ .outcome = outcome, .output = try out.toOwnedSlice(gpa) };
}
```

Three details. **End-of-file needs every copy of the write end closed.** The parent closes its own copy right after the `fork`; if it did not, `read` would block for ever even after the child exited, because the parent itself would still hold the write end. (Exercise 3 hits the same rule with two children.) **`poll` implements the deadline:** with `timeout_ms` set, the loop waits for data for at most the time that is left, and when time is up the parent sends `SIGKILL`; the child cannot catch that signal (§5.11). **The status is read last,** after the pipe closes, so the exit status and the output are both complete.

A process that was killed by a signal is reported as such, and a process killed by the deadline is reported as timed out:

<!-- run: ./zig-out/bin/launch sh -c 'kill -9 $$' -->
```console
$ ./zig-out/bin/launch sh -c 'kill -9 $$'
killed by signal 9
```
<!-- run: ./zig-out/bin/launch -t 200 sleep 5 -->
```console
$ ./zig-out/bin/launch -t 200 sleep 5
timed out, killed
```

The library has tests for each of these cases (exit status with captured output, a signal, the deadline, a failed `execve`, the environment reaching the child, the PATH search): `zig build test` runs them.

## 5.6 Zombies, orphans and reaping: `family`

Three words for what can happen to a process whose relative has died:

- A **zombie** is a process that has exited and whose parent has not yet called `wait`. It uses no memory and no CPU, only its slot in the process table and its exit status. A parent that never waits leaks them.
- An **orphan** is a process whose parent has exited. The kernel gives it a new parent: init (pid 1) or the nearest ancestor that declared itself a **subreaper** with `prctl(PR_SET_CHILD_SUBREAPER)`.
- **Reaping** is what `wait` does to a zombie: it returns the status and removes the entry.

A process is always in one state, and the letter is what `pinspect` and `ps` print:

```text
                 fork()
                   |
                   v
   +--------+  scheduled   +---------+   read(), sleep(), futex wait    +-------------+
   |   R    | -----------> |    R    | -------------------------------> |  S  asleep  |
   | ready  | <----------- | running | <------------------------------- | (can be     |
   +--------+  time slice  +----+----+   data arrives / signal / wake   |  signalled) |
                               |                                        +-------------+
                  exit()       |      SIGSTOP         +-----------+
                    v          +--------------------> | T stopped |  (SIGCONT resumes)
              +-----------+                           +-----------+
              | Z zombie  |  --- parent calls wait4 ---> gone from the table
              +-----------+
```

`D` (uninterruptible sleep, usually waiting for a disk) is the one state a signal cannot interrupt.

`family` makes one of each and prints the tree below itself with `pinspect --tree` at every step. It declares itself a subreaper so the output does not depend on whether the machine's init is `systemd`, a container's `sh` or something else.

```text
    step 1                  step 2                          step 3               step 4
  family [S]              family [S]                      family [S]            family [S]
    family [S]  (A)         family [Z]  (A, exited)         family [S]  (A1)      (no children;
      family [S] (A1)       family [S]  (A1, adopted)                              wait4(-1) = ECHILD)
```

<!-- run: ./zig-out/bin/family -->
```console
$ ./zig-out/bin/family
1. we forked A; A forked A1; both are asleep in read()
   family [S]
     family [S]
       family [S]
2. A has exited but we have not called wait: A is a zombie; A1 was adopted by us
   family [S]
     family [Z]
     family [S]
3. wait4(A) returned: exited=true, status 0; the zombie is gone
   family [S]
     family [S]
4. wait4(A1) returned: exited=true, status 0; no children left
   wait4(-1) now fails with CHILD
```

Read the second block: A has exited but we have not called `wait`, so it is a zombie (`Z`), and its own child A1 is now a child of `family`, no longer of A: it was adopted. After `wait4(A)` the zombie is gone. The last line, `CHILD`, is `ECHILD`: "you have no children (left) to wait for"; it is how a supervisor's `wait` loop knows to stop. The program waits for each state by polling `/proc/PID/stat` until the letter is the one it wants, instead of sleeping for a guessed time, so the output is the same on a loaded machine.

> **Why the program polls.** A state letter is a snapshot of something in motion: a child that has just been forked may still be `R` (running) for a moment before it blocks in `read`. So `family` waits, by polling `/proc`, for the state it means to show.

## 5.7 Threads: sharing everything

A thread is a process that shares the address space, the descriptor table and the signal handlers with its creator. Zig's `std.Thread.spawn` wraps `clone` for it. Sharing is the point and the danger: two threads that update the same memory without coordination lose updates.

`pool_demo` makes four threads add 1 to one shared counter 200,000 times each. Run with `race` it uses **no protection**:

```text
$ ./zig-out/bin/pool_demo race
expected 800000, got 246715; lost 553285 updates (differs every run)
$ ./zig-out/bin/pool_demo race
expected 800000, got 605380; lost 194620 updates (differs every run)
```

(Two runs on this machine, in a Debug build. The numbers are not pinned and will differ on yours. They are not small.) `p.* += 1` on a shared variable is three steps, load, add, store, and two threads can both load 5, both add 1, and both store 6.

```text
   thread 1:   load 5 ----> add -> 6 ----> store 6
   thread 2:        load 5 ----> add -> 6 ----> store 6        counter: 5 -> 6   (two increments, one visible)
   time  ---------------------------------------------------------------------->
```

## 5.8 A mutex from one word and a system call

The cure is mutual exclusion: only one thread at a time between `lock` and `unlock`. Zig 0.17.1 has `std.Io.Mutex`, but it takes the `Io` object on every call. I wanted the whole mechanism in front of you, so this chapter builds it from a `u32` and the `futex` system call, which is what the standard one does underneath.

A **futex** ("fast user-space mutex") is a kernel facility with two operations on a 32-bit word in memory: `FUTEX_WAIT(addr, expected)`: "if `*addr` still equals `expected`, put me to sleep on that address" (the check and the sleep are one atomic step, which is what makes it free of races), and `FUTEX_WAKE(addr, n)`: "wake up to `n` sleepers on that address". The word's meaning is entirely up to the program. Ours:

```text
   state word:   0 = unlocked      1 = locked, nobody waiting      2 = locked, somebody may be asleep

   lock():   0 -> 1  with one compare-and-swap?  done, never entered the kernel
             otherwise: swap in 2;  if the old value was 0 we own it, else FUTEX_WAIT(word, 2) and try again
   unlock(): swap in 0;  if the old value was 2, FUTEX_WAKE(word, 1)
```

<!-- listing: src/futex.zig:7-19 -->
```zig
pub const Mutex = struct {
    state: std.atomic.Value(u32) = .init(0),

    pub fn lock(m: *Mutex) void {
        if (m.state.cmpxchgStrong(0, 1, .acquire, .monotonic) == null) return; // got it without the kernel
        // slow path: say "locked with waiters" (2) and sleep until the word changes; whoever gets 0 back owns the lock
        while (m.state.swap(2, .acquire) != 0) wait(&m.state.raw, 2);
    }

    pub fn unlock(m: *Mutex) void {
        if (m.state.swap(0, .release) == 2) wake(&m.state.raw, 1); // wake one sleeper, if there may be any
    }
};
```

The uncontended case, which is nearly every case, is one atomic instruction and no system call. The condition variable beside it is a counter that changes on every `signal`; a waiter notes the counter, releases the mutex, sleeps on the counter, and takes the mutex again:

<!-- listing: src/futex.zig:21-42 -->
```zig
/// A condition variable on the same idea: a counter that changes on every signal.
pub const Condition = struct {
    seq: std.atomic.Value(u32) = .init(0),

    /// Release `m`, sleep until signalled, take `m` again. Callers re-check their condition in a loop (spurious wake-ups happen).
    pub fn wait(c: *Condition, m: *Mutex) void {
        const seen = c.seq.load(.monotonic);
        m.unlock();
        waitOn(&c.seq.raw, seen);
        m.lock();
    }

    pub fn signal(c: *Condition) void {
        _ = c.seq.fetchAdd(1, .release);
        wake(&c.seq.raw, 1);
    }

    pub fn broadcast(c: *Condition) void {
        _ = c.seq.fetchAdd(1, .release);
        wake(&c.seq.raw, std.math.maxInt(i32));
    }
};
```

A caller must loop (`while (!condition) cond.wait(&m)`) because a wake-up says "something changed", not "your condition holds". The test in `futex.zig` runs four threads that each take the mutex 50,000 times to bump a counter; it expects exactly 200,000.

<!-- expect: ./zig-out/bin/pool_demo => futex mutex: 800000 -->

<!-- run: ./zig-out/bin/pool_demo | sed -n 1,3p -->
```console
$ ./zig-out/bin/pool_demo | sed -n 1,3p
4 threads x 200000 increments = 800000 expected
futex mutex: 800000
atomic add:  800000
```

The same counter with `fetchAdd`, a single atomic read-modify-write instruction (`lock xadd`, see Book 1), also gets the right answer, and it needs no lock at all because the whole update is one indivisible step. Use an atomic for one word; use a mutex when several variables must change together.

## 5.9 A thread pool

Starting a thread costs a system call, a stack and a scheduler entry. A **pool** starts N threads once and feeds them tasks. Ours has one bounded queue (a ring buffer), one mutex, and three condition variables:

```text
   submit(task)                    queue (capacity 16)                    workers (4 threads)
   +----------+      +---------+---------+---------+-----+---------+      +-----------+
   | blocks   | ---> | task 7  | task 8  | task 9  | ... |  free   | ---> | worker 1  | run task
   | when the |      +---------+---------+---------+-----+---------+      | worker 2  | outside
   | queue is |       head ^                      len = 3                  | worker 3  | the lock
   | full     |                                                           | worker 4  |
   +----------+     not_full  <--- signalled when a worker takes a task    +-----------+
                    not_empty ---> signalled when a task is queued
                    idle      ---> broadcast when the queue is empty and no task is running (wait() sleeps here)
```

<!-- listing: src/pool.zig:56-71 -->
```zig
    pub fn submit(p: *Pool, func: *const fn (*anyopaque) void, ctx: *anyopaque) void {
        p.mutex.lock();
        defer p.mutex.unlock();
        while (p.len == p.queue.len) p.not_full.wait(&p.mutex);
        p.queue[(p.head + p.len) % p.queue.len] = .{ .func = func, .ctx = ctx };
        p.len += 1;
        p.not_empty.signal();
    }

    /// Block until the queue is empty and no task is running.
    pub fn wait(p: *Pool) void {
        p.mutex.lock();
        defer p.mutex.unlock();
        while (p.len > 0 or p.running > 0) p.idle.wait(&p.mutex);
    }
};
```

<!-- listing: src/pool.zig:73-90 -->
```zig
fn worker(p: *Pool) void {
    p.mutex.lock();
    while (true) {
        while (p.len == 0 and !p.stop) p.not_empty.wait(&p.mutex);
        if (p.len == 0 and p.stop) break;
        const t = p.queue[p.head];
        p.head = (p.head + 1) % p.queue.len;
        p.len -= 1;
        p.running += 1;
        p.not_full.signal();
        p.mutex.unlock();
        t.func(t.ctx); // run the task WITHOUT holding the lock
        p.mutex.lock();
        p.running -= 1;
        if (p.len == 0 and p.running == 0) p.idle.broadcast();
    }
    p.mutex.unlock();
}
```

The rule that matters is in the middle of `worker`: **the task runs without the lock held.** If it ran under the lock the pool would execute one task at a time, with the extra cost of all those threads. The test and the demo run 1,000 tasks (the squares of 1 to 1,000) on four workers through a queue of only 16 slots, so `submit` really does block; the sum of squares from 1 to 1,000 is 333,833,500.

<!-- expect: ./zig-out/bin/pool_demo => 333833500 -->

<!-- run: ./zig-out/bin/pool_demo | sed -n 4p -->
```console
$ ./zig-out/bin/pool_demo | sed -n 4p
pool: sum of squares 1..1000 = 333833500
```

## 5.10 What goes wrong, and how to see it

Four problems every threaded program can have:

1. **A lost update** (§5.7): two threads write the same variable. Fix: a lock or an atomic.
2. **A lost wake-up:** a thread checks a condition, then sleeps, and the signal arrives between the two. The futex design above avoids it because `FUTEX_WAIT` checks the word and sleeps in one step; the condition variable reads its counter *while holding the mutex*, so a `signal` (made while holding it too) cannot slip between the read and the sleep.
3. **A deadlock:** thread A holds lock 1 and wants lock 2, thread B holds 2 and wants 1. Nothing in this chapter's code takes two locks at once, which is why it cannot happen to it; exercise 6 makes one on purpose and finds it from `/proc`.
4. **Holding a lock too long:** the pool's rule above.

> **Why the counter is read before the unlock.** In `Condition.wait` the order is: read the counter, release the mutex, sleep on the counter, take the mutex. With the order "release, then read" a `signal` that lands between the release and the read changes the counter *before* it is read, the waiter then sleeps on the new value, and nobody will ever change it again: a lost wake-up. I did not run the wrong order; this is the argument, and the futex's "sleep only if the word still equals what I read" is what makes the right order safe.

## 5.11 Signals

A **signal** is a small asynchronous message from the kernel or another process: "you did something illegal" (`SIGSEGV`), "a child changed state" (`SIGCHLD`), "please stop" (`SIGTERM`), "stop now, no discussion" (`SIGKILL`). The target either gets the default action (terminate, stop, ignore), runs a **handler** the program installed, or has the signal **blocked**, in which case it waits **pending** until unblocked. Three facts to verify, which `sigdemo` does:

<!-- expect: ./zig-out/bin/sigdemo => the handler ran 1 time(s) -->

<!-- run: ./zig-out/bin/sigdemo -->
```console
$ ./zig-out/bin/sigdemo
1. handler installed, kill(self, SIGUSR1): the handler ran 1 time(s)
2. SIGUSR1 blocked, sent twice: pending=true, handler ran 0 time(s)
   unblocked: pending=false, handler ran 1 time(s)  (two sent, one delivered: standard signals do not queue)
3. sigaction(SIGKILL) fails with INVAL
4. kill(self, 0) -> SUCCESS; kill(no such pid, 0) -> SRCH
```

- A handler runs *in the middle of whatever the program was doing*, on the same thread. It may only call **async-signal-safe** functions (`man 7 signal-safety`): an atomic add, a raw `write`, `_exit`. It must not take a lock the interrupted code might hold, and must not call `malloc`. Ours does one atomic add.
- **Standard signals do not queue.** Two `SIGUSR1`s sent while the signal was blocked gave one delivery. Code that must not miss a `SIGCHLD` has to reap in a loop (exercise 4).
- **`SIGKILL` and `SIGSTOP` cannot be caught, blocked or ignored.** `std.os.linux.sigaction` asserts that before it makes the call, so the demo makes the raw system call to hear the kernel say `EINVAL` itself.
- Signal 0 sends nothing: `kill(pid, 0)` asks whether the process exists and whether you may signal it. That is how a supervisor checks for life.

## 5.12 Scheduling concepts

The kernel decides which thread runs on which CPU. What a program can see and change about that, without privilege:

<!-- run: ./zig-out/bin/sched_demo -->
```console
$ ./zig-out/bin/sched_demo
1. policy 0 (0 is SCHED_OTHER); the real-time policies have priorities up to 99
2. nice raised by one: true; setting it back fails with ACCES (only privileged processes may lower it)
3. sched_setscheduler(SCHED_FIFO) -> PERM
4. five sleeps of 2 ms cost at least five voluntary context switches: true
5. allowed to run on at least one CPU: true
```

- **Policy.** Ordinary processes use `SCHED_OTHER`, the fair share policy (the number 0). Real-time policies (`SCHED_FIFO`, `SCHED_RR`) run until they block, ahead of all ordinary threads, with priorities up to 99.
- **Niceness** is the knob for ordinary processes: a number from -20 to 19, higher meaning "more polite". Anyone may raise it; lowering it back needs privilege (`EACCES`), because otherwise a process could take CPU time from others and nothing would stop it. The raw call returns `20 - nice` so that the result is never negative.
- **Real-time policy** needs privilege (`EPERM` above): a runaway `SCHED_FIFO` thread can lock a machine.
- A **voluntary context switch** is a thread giving up the CPU (a sleep, a blocking read); an **involuntary** one is the scheduler taking it away (the time slice ended). `getrusage` counts both: five sleeps cost at least five voluntary switches.

> **Look it up.** `man 7 sched` (policies, priorities, the fair scheduler), `man 2 sched_setscheduler`, `man 2 setpriority`.

## 5.13 The one-minute tour of the process tree

`pinspect --tree PID` reads every numeric entry of `/proc`, parses each `stat`, and prints the descendants of one process in pid order. It is what `family` uses to show the family; you can also point it at any process of yours. On a real desktop the answer is long and differs everywhere, so there is nothing here to pin. The code is 25 lines (`src/pinspect.zig`, from `printTree`): list `/proc` with `getdents64`, keep the entries that are numbers, find the children of the root by `ppid`.

## 5.14 Processes that share: threads, `clone` and shared memory

A thread, a process and a "process that shares one page" are all `clone` with different flags. Chapter 6 uses `MAP_SHARED` memory to share one page between a parent and its child (§6.10) and `fork`'s copy-on-write to show how cheap the copy is (§6.9).

## 5.15 Milestone: the inspection utility, complete

`pinspect` is now the chapter's milestone: given a pid (or `self`) it reports the name, state, thread count, open descriptors, memory size and context-switch counts, and `--tree` shows the processes below it. Its parser is tested against a name with parentheses; its reading code is tested on the test process itself.

## 5.16 Guided exercises

Every solution is in [`book_003/exercises/solutions/ch05/`](../../exercises/solutions/ch05/); `check_ch05.py` builds and runs them.

1. **Exit status or signal?** Use `launch` and a shell to show that "killed by signal 9" and "exit status 137" describe the same event differently. Which is the real fact, and which is the shell's convention?
2. **A zombie on demand.** Write a program that forks a child which exits at once, shows the child's state from `/proc/PID/stat` *before* waiting (it must say `Z`), then waits and shows that the `/proc` entry is gone.
3. **A pipeline by hand.** Without `launch`: `fork` twice, connect the first child's standard output to the second child's standard input with a pipe and `dup2`, and run `echo hello | tr a-z A-Z`. What happens if the parent forgets to close its copy of the write end?
4. **Three children, one signal.** Install a `SIGCHLD` handler, fork three children that exit at once, and make sure all three are reaped. Why does the handler have to loop?
5. **Use the pool.** Count the primes below 100,000 with the chapter's thread pool: eight tasks, each with its own range of 12,500 numbers.
6. **A deadlock, caught.** Write two threads that take two futex mutexes in opposite orders, with a short sleep between the two locks so that the deadlock is certain. From the main thread, read `/proc/self/task/TID/stat` and `/proc/self/task/TID/syscall` of both threads and say what each is doing.

## 5.17 Independent challenge: a restarting supervisor

Using `launcher.run`, write `supervise`: run a command; if it exits with a non-zero status, run it again, up to three runs in all; report each outcome and the final result. It must not hang if the command hangs (use the deadline). Test it with a command that fails twice and succeeds on the third run. The solution is `challenge_restart.zig`.

## 5.18 Documentation exercise

`man 2 fork` says that the child's set of pending signals is initially empty and that it inherits a copy of the parent's signal mask. Verify both claims on this machine, with a program, using `/proc/self/status` (the fields `ShdPnd` and `SigBlk`). The solution is `doc_fork_pending.zig`; its output is two lines, one for the child and one for the parent.

## 5.19 Summary

- A process is an address space, a descriptor table, an identity, signal state and one or more threads. A thread is a schedulable context sharing its process's address space.
- `fork` copies, `execve` replaces, `wait4` collects. A child that exited and was not waited for is a zombie; a child whose parent exited is adopted by init or a subreaper.
- A pipe's reader sees end-of-file only when **every** copy of the write end is closed.
- An update shared between threads needs a lock or an atomic. A futex mutex is one word and two system calls (`WAIT` and `WAKE`), entered only on contention.
- A pool is a queue, a lock and condition variables; the task runs outside the lock.
- Signals are asynchronous, do not queue, and handlers may only do async-signal-safe things.
- Everything the kernel knows about a process is readable in `/proc`.

**What to carry forward.** `launcher.run` and `procfs` are the building blocks for anything that starts and watches processes (a supervisor, a shell, a test runner); the exercise-5 and challenge programs are small versions of those. The futex mutex and condition variable are the threading machinery for any later chapter that needs threads. Chapter 6 uses `fork` for copy-on-write and shared memory.
