# Chapter 14 — Interprocess Communication

<!-- diagrams: 6 -->

**Prerequisites:** [Chapter 13](../13-networking/README.md) (sockets, `poll` and `epoll`, framing, the `sys.zig` layer over system calls), [Book 1, Chapter 21](../../../book_001/chapters/21-files/README.md) (file descriptors), [Book 2, Chapter 13](../../../book_002/chapters/13-system-and-library-interfaces/README.md) (reading system calls with `strace`). Book 3, Chapter 5 (processes and threads) goes deeper into what `fork` does; this chapter uses only the part that matters for communication.

**By the end of this chapter you can:**
- Explain why two processes cannot just share a variable, and name the channels the kernel offers instead.
- Use pipes, named pipes (FIFOs) and UNIX domain sockets, including passing an open file descriptor to another process.
- Share memory between processes, show what goes wrong without synchronization, and fix it with atomics and a futex-based mutex.
- Use a POSIX message queue through the raw system calls, and say what its priorities do.
- Predict what signals do: which ones coalesce, which queue, what interrupts a blocked call, why a handler may do almost nothing.
- Use `eventfd` and `flock` for synchronization.
- Choose between the mechanisms for a given problem.
- Build cooperating processes (`workq`: a master, forked workers, shared input, a crash that the master survives) and test them against a model.

Every lab runs as an ordinary user, with no network and no privileges.

## 14.1 Why a channel is needed

A process has its own address space: an address means something only inside the process that uses it. A pointer passed to another process is a number that points somewhere else, or nowhere. So everything two processes share has to be arranged **through the kernel**, which can see both. There are four ways, and this chapter covers all of them:

```text
    process A                     the kernel                      process B
   ┌───────────┐                                                ┌───────────┐
   │ own memory│ ── write() ──>  pipe / socket / queue  ── read() ──> own memory│   bytes copied
   │           │                                                │           │   through the kernel
   │           │ <══════ one physical page, mapped into both ══════>           │   shared memory:
   │           │                                                │           │   no copy, no kernel
   │           │ ── kill() ───>  signal (a bit, no data) ────────────>         │   a number, no data
   │           │ ── open() ───>  FIFO, file, lock  <─────────── open() ──      │   a name in the
   └───────────┘                                                └───────────┘   file system
```

Pipes, sockets and message queues **copy** bytes into and out of kernel buffers; shared memory **maps the same page** into both processes, which is the fastest and the only one where you have to take care of order and visibility yourself; signals carry (almost) no data; files and locks coordinate through names.

All the programs in this chapter create their processes with `fork`, because it keeps the labs short: a child starts as a copy of its parent, **including every open file descriptor**, and that inheritance is what makes a pipe between them possible. `src/sys.zig` (Chapter 13's file with a few additions: `fork`, `waitFor`, `pipe`, `read`, `write`) wraps the calls. One rule for Zig programs: in the child after `fork` use only system calls and your own code. The standard library's runtime (allocators, buffered writers that hold state, threads) was copied mid-flight and may not be consistent; that is why these programs print with `sys.print`, which is one `write`.

## 14.2 Pipes

A **pipe** is a kernel buffer with two descriptors, one to write into and one to read from. Bytes come out in the order they went in, once. `pipes` runs five experiments:

<!-- run: ./zig-out/bin/pipes -->
```text
$ ./zig-out/bin/pipes
child read 20 bytes: hello through a pipe
child exit status 0
pipe capacity: 65536 bytes
filled with 4096-byte writes until EAGAIN: 65536 bytes
write end open:   reader readable within 100 ms? false
write end closed: reader readable? true, read returns 0
write to a pipe with no reader: BrokenPipe (PIPE)
```

```text
   parent                                     child
  ┌──────────┐   fds[1] ─> ┌─────────────┐ ─> fds[0]   ┌──────────┐
  │ write()  │ ──────────> │ kernel      │ ──────────> │ read()   │
  └──────────┘             │ buffer 64 KiB             └──────────┘
   (closes fds[0])         └─────────────┘              (closes fds[1])
```

What the output says, in order:

1. **The basic case.** The child reads until `read` returns 0. That zero means *end of file*, and it comes only when **every** descriptor for the write end is closed. That is why each process closes the end it does not use (the `sys.close(fds[1])` in the child).
2. **Capacity.** A pipe holds 65,536 bytes by default (16 pages). A non-blocking write into a full pipe fails with `EAGAIN`; a blocking one sleeps until the reader makes room. That sleeping is the **back-pressure** of Chapter 13 again: a fast producer cannot outrun a slow consumer by more than the buffer.
3. **The stray writer.** With the write end still open the reader is not ready; after it is closed, the reader is ready and `read` returns 0. A forgotten write end is the classic reason a pipeline never finishes (exercise 2 makes you cause it).
4. **No reader.** Writing to a pipe whose read end is closed is an error (`EPIPE`) and, by default, kills the writer with `SIGPIPE`. The program ignores `SIGPIPE` here to see the error code; Chapter 13's `net.send` avoided the signal with `MSG_NOSIGNAL`.

> **Look it up.** `man 7 pipe` is the reference: capacity, `PIPE_BUF`, what is atomic (the documentation exercise checks one sentence of it).

### 14.2.1 What a shell does with `|`

A shell pipeline `a | b | c` is `pipe`, `fork`, `dup2`, `execve`. `pipeline` does exactly that, with no shell:

<!-- listing: src/pipeline.zig:24-76 -->
```zig
pub fn main(init: std.process.Init) !void {
    var argv: [max_stages]Argv = undefined;
    var n_stages: usize = 0;
    var k: usize = 0;
    var it = init.minimal.args.iterate();
    _ = it.next();
    while (it.next()) |a| {
        if (std.mem.eql(u8, a, "--")) {
            argv[n_stages][k] = null;
            n_stages += 1;
            k = 0;
            continue;
        }
        if (n_stages == max_stages or k == max_args) sys.exit(2);
        argv[n_stages][k] = a.ptr;
        k += 1;
    }
    if (k == 0) sys.exit(2);
    argv[n_stages][k] = null;
    n_stages += 1;

    var pipes: [max_stages - 1][2]i32 = undefined;
    for (0..n_stages - 1) |i| pipes[i] = try sys.pipe();
    const path_env = init.minimal.environ.getPosix("PATH") orelse "/usr/bin:/bin";
    var pids: [max_stages]i32 = undefined;
    for (0..n_stages) |i| {
        pids[i] = try sys.fork();
        if (pids[i] != 0) continue;
        // ---- child: connect stdin and stdout, then become the program
        if (i > 0) _ = linux.dup2(pipes[i - 1][0], 0);
        if (i + 1 < n_stages) _ = linux.dup2(pipes[i][1], 1);
        var buf: [512:0]u8 = undefined;
        const exe = findExe(path_env, std.mem.span(argv[i][0].?), &buf) orelse {
            sys.eprint("pipeline: {s}: not found\n", .{argv[i][0].?});
            sys.exit(127);
        };
        const envp = init.minimal.environ.block.slice.ptr;
        const rc = linux.execve(exe, @ptrCast(&argv[i]), envp);
        _ = sys.check(rc) catch {};
        sys.eprint("pipeline: {s}: exec failed ({s})\n", .{ argv[i][0].?, sys.errName() });
        sys.exit(126);
    }
    for (pipes[0 .. n_stages - 1]) |p| {
        sys.close(p[0]);
        sys.close(p[1]);
    }
    var last: u8 = 0;
    for (pids[0..n_stages], 0..) |pid, i| {
        const st = try sys.waitFor(pid);
        if (i + 1 == n_stages) last = sys.exitCode(st) orelse 128 + @as(u8, @intCast(st & 0x7f));
    }
    sys.exit(last);
}
```

Read the child branch: `dup2(pipes[i-1][0], 0)` makes the previous pipe's read end the child's standard input; `dup2(pipes[i][1], 1)` makes the next pipe's write end its standard output; `execve` replaces the child with the program. All the pipes were created with `O_CLOEXEC`, so the extra descriptors close themselves at `execve`; the descriptors that `dup2` made are *new* ones without the flag, so they survive. The parent closes its own copies after forking: without that, nobody sees end of file.

<!-- run: ./zig-out/bin/pipeline printf 'b\na\nb\n' -- sort -- uniq -c -->
```text
$ ./zig-out/bin/pipeline printf 'b\na\nb\n' -- sort -- uniq -c
      1 a
      2 b
```

`std.process.spawn` in Zig's standard library does this job for ordinary programs. Doing it by hand is how you learn what it does, and Chapter 15's supervisor needs the control only `fork`+`execve` give.

## 14.3 Named pipes

A pipe has no name: only related processes that inherited the descriptors can use it. A **FIFO** is a pipe with a name in the file system, so any two processes that can open the name can talk. `fifo` creates one (`mknod` with the type bit for a FIFO), forks a writer, and reads:

<!-- listing: src/fifo.zig:8-33 -->
```zig
pub fn main(init: std.process.Init) !void {
    var it = init.minimal.args.iterate();
    _ = it.next();
    const path = it.next() orelse sys.exit(2);
    _ = try sys.check(linux.mknod(path.ptr, linux.S.IFIFO | 0o600, 0));
    defer _ = linux.unlink(path.ptr);
    const pid = try sys.fork();
    if (pid == 0) {
        const fd: i32 = @intCast(sys.check(linux.open(path.ptr, .{ .ACCMODE = .WRONLY }, 0)) catch sys.exit(1));
        _ = sys.write(fd, "message through a FIFO") catch sys.exit(1);
        sys.close(fd);
        sys.exit(0);
    }
    sys.sleepMs(100); // the writer is already blocked in open: nothing happens until a reader appears
    const fd: i32 = @intCast(try sys.check(linux.open(path.ptr, .{ .ACCMODE = .RDONLY }, 0)));
    var buf: [64]u8 = undefined;
    var total: usize = 0;
    while (true) {
        const n = try sys.read(fd, buf[total..]);
        if (n == 0) break;
        total += n;
    }
    sys.close(fd);
    _ = try sys.waitFor(pid);
    sys.print("read {d} bytes: {s}\n", .{ total, buf[0..total] });
}
```

The behaviour to remember: `open` on a FIFO **blocks until the other end is opened too**. The child's `open` for writing waits until the parent opens for reading (the parent sleeps 100 ms first, to prove that nothing happens before). The second part of the demo uses two unrelated shell processes:

<!-- run: ./demos/fifo.sh -->
```text
$ ./demos/fifo.sh
read 22 bytes: message through a FIFO
--- two unrelated shell processes, one FIFO
type: fifo
written by a different process
```

A FIFO is a file only in name: `stat` says `fifo`, nothing is stored, and the data never touches a disk. It has the weakness of all pipes: one direction, no boundaries, no way to know who is on the other end.

## 14.4 UNIX domain sockets

A **UNIX domain socket** is a socket (Chapter 13's calls) whose address is a name on this machine instead of an IP address and port. It is bidirectional, it can keep message boundaries (`SOCK_DGRAM` or `SOCK_SEQPACKET`), it can tell a server **who** is connecting, and it can carry **file descriptors**. `unixsock` shows five things:

<!-- run: ./demos/unixsock.sh -->
```text
$ ./demos/unixsock.sh
socketpair: the other end read ping
socketpair: and it is two-way: pong came back
datagram pair: two writes, first read returned 2 bytes
named socket: read 'hello from the client'
SO_PEERCRED: the peer's pid is the child's: true, uid is ours: true
after close, the socket file still exists: true
second bind: AddressInUse (ADDRINUSE)
abstract name: bound twice in a row, no file to remove
```

- `socketpair` makes two connected sockets with no name at all: a bidirectional pipe.
- A datagram pair keeps boundaries: two writes of 2 bytes, the first read returned 2.
- A named socket: the server `bind`s a path, the client `connect`s to it. The server then asks the kernel for the peer's credentials (`SO_PEERCRED`): the **process id and the user id of the process on the other end**, filled in by the kernel and not forgeable by the client. A TCP server cannot learn that. It is why a local service (a database, a supervisor) can accept commands over a UNIX socket and check who sent them.
- The socket **file** stays after the server exits, and `bind` to an existing name fails with `EADDRINUSE`: a server that wants to restart must `unlink` the path first (or on startup, if it is sure no other instance runs).
- An **abstract** name (the address starts with a zero byte) is not in the file system: it needs no cleanup and vanishes with its last socket.

The address is `struct sockaddr_un`: a 2-byte family and a 108-byte path. The length argument of `bind` and `connect` is the family plus the path **including its terminating zero** (`addrLen` in the source): get it wrong and for an abstract socket the name silently includes garbage.

### 14.4.1 Passing a file descriptor

The unusual thing a UNIX socket can do is send an **open file** to another process. The message carries a control block (`SCM_RIGHTS`) holding descriptor numbers; the kernel installs matching new descriptors in the receiver. `fdpass` opens a file in the parent, writes a secret into it, and sends the descriptor to a child that never opens the file itself:

<!-- listing: src/fdpass.zig:12-29 -->
```zig
pub fn sendFd(sock: i32, fd: i32) !void {
    var byte = [1]u8{'F'}; // at least one byte of ordinary data must travel with the descriptor
    var iov = [1]std.posix.iovec_const{.{ .base = &byte, .len = 1 }};
    var ctl: [cmsg_space]u8 align(8) = @splat(0);
    const hdr: *linux.cmsghdr = @ptrCast(&ctl);
    hdr.* = .{ .len = 16 + 4, .level = SOL_SOCKET, .type = SCM_RIGHTS };
    std.mem.writeInt(i32, ctl[16..20], fd, .little);
    const msg: linux.msghdr_const = .{
        .name = null,
        .namelen = 0,
        .iov = &iov,
        .iovlen = 1,
        .control = &ctl,
        .controllen = cmsg_space,
        .flags = 0,
    };
    _ = try sys.check(linux.sendmsg(sock, &msg, 0));
}
```

(The control message layout is `cmsghdr`: a length, a level, a type, then the data, with the whole thing padded to 8 bytes. A message must carry at least one byte of ordinary data besides the control block: that is the `byte` in the listing.)

```text
   parent's descriptors            kernel                         child's descriptors
   3 ──────────────────┐       ┌──────────────────────────┐     ┌────────────────── 3
                        └─────> │ open file description    │ <───┘   (a NEW number, installed by
                                │ offset 0 ... 22          │          the kernel during recvmsg)
                                │ -> the file              │
                                └──────────────────────────┘
```

<!-- run: ./demos/fdpass.sh -->
```text
$ ./demos/fdpass.sh
child received a descriptor and read: secret from the parent
child exit status 0
the parent's file offset is now 22: the descriptor is the same open file, not a copy
```

The last line is the instructive one. The child's `read` moved the **file offset**, and the parent sees the change: both descriptors refer to the *same open file description* in the kernel, not to copies. Passing a descriptor shares the open file, offset and all. This is how a privileged process opens a file or a port and hands it to an unprivileged worker, and how a web server hands an accepted connection to a worker process.

## 14.5 Shared memory

Pipes and sockets copy every byte twice, in and out of the kernel. **Shared memory** copies nothing: the same physical page appears in both address spaces. `memfd_create` makes an anonymous file that lives in memory, `ftruncate` sizes it, and `mmap` with `MAP_SHARED` maps it; the mapping is inherited across `fork`. (`shm_open` in C is just `open` on a file under `/dev/shm`; `memfd_create` needs no name and no cleanup.)

```text
   process A                           physical memory                      process B
  virtual page 0x7f10_0000 ─────────┐                                ┌──── virtual page 0x7fa3_4000
                                    v                                v
                              ┌──────────────┐
                              │ one 4 KiB page │   MAP_SHARED: both see every store
                              └──────────────┘
   MAP_PRIVATE would give each process its own copy-on-write copy after the first write
```

`shm` starts with the difference between the two kinds of mapping, then makes both processes hammer the same counters:

<!-- run: ./zig-out/bin/shm -->
```text
$ ./zig-out/bin/shm
shared mapping:  the parent sees 'written by the child'
private mapping: the parent still sees 'written by the child' (the child's PRIVATE stayed in the child)
plain increments:  lost updates: true
atomic increments: 10000000
mutex increments:  400000
```

The first two lines: a write through the shared mapping is seen by the parent; a write through a *private* mapping of the same file stays in the child (the page is copied on the first write: **copy-on-write**).

The last three lines are the real lesson. Each process incremented a counter 5,000,000 times:

- **Plain increments lose updates.** `x += 1` is three steps (load, add, store); when both processes load the same old value, one increment is lost. The program prints only *whether* updates were lost: the number lost varies from run to run, and on a busy machine it varies a lot. This is a **data race**: the result is not wrong by a predictable amount, it is wrong unpredictably.
- **An atomic add never loses.** `@atomicRmw` makes the read-modify-write one indivisible step (a `lock`-prefixed instruction on x86): exactly 10,000,000.
- **A mutex makes a longer sequence indivisible.** The third counter uses plain increments, but each is inside `lock`/`unlock`, so exactly 400,000. Atomics protect one word; a mutex protects any amount of code.

The mutex is worth reading, because it is how every `pthread_mutex_t` works underneath. A **futex** ("fast userspace mutex") is a kernel facility with two operations on an address: *wait while this word has this value*, and *wake one waiter*. The lock is a word in shared memory with three states; the kernel is entered only when there is contention:

<!-- listing: src/shm.zig:33-36 -->
```zig
pub fn lock(m: *u32) void {
    if (@cmpxchgStrong(u32, m, 0, 1, .acquire, .monotonic) == null) return; // uncontended: no system call
    while (@atomicRmw(u32, m, .Xchg, 2, .acquire) != 0) futexWait(m, 2); // contended: sleep while it is 2
}
```

<!-- listing: src/shm.zig:38-40 -->
```zig
pub fn unlock(m: *u32) void {
    if (@atomicRmw(u32, m, .Xchg, 0, .release) == 2) futexWake(m); // somebody sleeps: wake one
}
```

```text
   state:   0 unlocked          1 locked, nobody waiting          2 locked, somebody may be asleep

   A: lock     0 -> 1 (compare-and-swap, no system call)           A holds the lock
   B: lock     CAS fails; set the state to 2; futex_wait while it is 2   B sleeps in the kernel
   A: unlock   swap in 0; the old value was 2 -> futex_wake(1)           B wakes
   B:          swap in 2 (it cannot know if others wait); old value 0 -> B holds the lock
```

State 0 is unlocked, 1 is locked with nobody waiting, 2 is locked with possible waiters. `lock` first tries `0 → 1` with a compare-and-swap (no system call). If that fails it sets the state to 2 (meaning "someone is waiting") and sleeps in `futex_wait` *while the word is 2*; `unlock` swaps in 0 and wakes one sleeper only if the old value was 2. The futex is **not private** (`private = false`), because the processes map the page at different addresses: the kernel then identifies the word by the physical page, not the virtual address.

> **Look it up.** `man 2 futex` and `man 7 futex` describe the operations; Ulrich Drepper's "Futexes Are Tricky" (not cached; I did not re-read it for this chapter) is the classic account of why this protocol has three states and not two. The code above is the three-state design, and its correctness is **tested, not proved** here: 400,000 increments exact is evidence, not a proof.

## 14.6 Message queues

A **POSIX message queue** is a kernel queue of whole messages, each with a priority, readable by any process that knows its name. Zig 0.17.1's standard library has no wrapper for it, so `mq` calls the system calls directly: `mq_open`, `mq_timedsend`, `mq_timedreceive`, `mq_getsetattr` and `mq_unlink`. (C programs use the library function `mq_open`, which requires a name starting with `/`; the *system call* takes the name without the slash. The C library strips it.)

<!-- run: ./zig-out/bin/mq -->
```text
$ ./zig-out/bin/mq
queued: 3
received 'high' (priority 9)
received 'middle' (priority 5)
received 'low' (priority 1)
send number 5: WouldBlock
receive with an 8-byte buffer: Unexpected (MSGSIZE)
child opened the queue by name and received 1 byte(s)
```

- Messages come out **by priority**, highest first, not by arrival: `high` (9) before `middle` (5) before `low` (1), though they went in as low, high, middle. Within one priority, first in first out.
- Each message is received **whole**. The receive buffer must be at least as large as the queue's maximum message size, or the call fails with `EMSGSIZE` (the line about the 8-byte buffer): there is no partial read as with a stream.
- The queue is **bounded** (here 4 messages; the system default is 10, exercise 4): with `O_NONBLOCK` the fifth send gets `EAGAIN`, without it the sender sleeps. A bounded queue is back-pressure by construction.
- The queue **outlives** its creator until it is unlinked (`mq_unlink`): a crashed program leaves its queue behind, which is why `mq` unlinks any old one first. A child opened it by name and received a message.

Message queues are rarely the best choice today: a UNIX `SOCK_SEQPACKET` socket also keeps boundaries and works with `epoll`, which POSIX queue descriptors only partly do. They are worth knowing because you will meet them, and because priorities are something sockets do not have. (System V message queues, `msgget`, are the older interface; the standard library has no wrapper for them either and this book does not use them.)

## 14.7 Signals

A signal is a notification delivered to a process: "something happened", carrying almost no information. The kernel interrupts the process (or marks the signal pending if it is blocked), and the default action, or a **handler** the program installed, runs. `signals` runs four experiments:

<!-- run: ./zig-out/bin/signals -->
```text
$ ./zig-out/bin/signals
SIGUSR1: sent 3 times, delivered 1 time
signal 40 (real-time): sent 3 times, delivered 3 times, values 10 20 30
no SA_RESTART: read failed with INTR, the handler ran 1 time(s)
SA_RESTART: read returned 1 byte(s) after the handler ran 1 time(s)
child A: exited=true, exit status 3
child B: signaled=true, signal 9 (SIGKILL)
2 children died, SIGCHLD delivered 1 time, wait4(WNOHANG) reaped 2
```

1. **Standard signals do not queue.** `SIGUSR1` sent three times while blocked was delivered **once**: a signal is a bit in a mask, not a counter. Signal 40 is a **real-time** signal; those do queue, in order, and carry an integer (`sigqueue`; here the values 10, 20, 30): three sent, three delivered. If you need a count, a standard signal is the wrong tool.
2. **A signal interrupts a blocked system call.** Without `SA_RESTART` the parent's `read` on an empty pipe failed with `EINTR` when the handler ran; with `SA_RESTART` the kernel restarted the `read`, which then returned the byte that arrived later. Every loop around a blocking call must either handle `EINTR` or set `SA_RESTART`: `sys.read` retries, the raw `linux.read` in the experiment does not.
3. **A child's death is a signal, and two deaths may be one.** Two children died while the parent was not looking; `SIGCHLD` was delivered **once**. The parent therefore calls `wait4(-1, WNOHANG)` in a loop until nothing is left to reap: it reaped two children from one signal. The status decodes with `WIFEXITED`/`WEXITSTATUS` (child A: exit status 3) and `WIFSIGNALED`/`WTERMSIG` (child B: killed by signal 9). Chapter 15's supervisor depends on exactly this.
4. **`signalfd`.** The experiments read signals from a file descriptor instead of running a handler: block the signal with `sigprocmask`, create a `signalfd`, and `read` fixed-size `signalfd_siginfo` records (the signal number, the sender's pid, the attached integer, the child's exit status). A signal becomes ordinary input that `poll` and `epoll` can wait on, together with sockets, and there is no handler at all.

### 14.7.1 What a handler may do

A handler runs between two instructions of whatever the program was doing, possibly in the middle of `malloc` or of a buffered write. It may therefore call only **async-signal-safe** functions (`man 7 signal-safety` lists them: `write`, `kill`, `_exit` and a few dozen more), and touch only atomic variables. The handler in the lab increments an atomic counter and nothing else. Anything more goes into the main loop: the **self-pipe trick** (exercise 5) has the handler `write` one byte to a pipe that the main loop reads, and `signalfd` is its modern replacement. Signal handlers are shared by all threads of a process, and `sigaction` flags matter (`SA_RESTART`, `SA_NODEFER`); use `sigaction`, never the old `signal`.

## 14.8 Eventfd and file locks

Two small tools that finish the set. An **`eventfd`** is a counter in a file descriptor: `write` adds a 64-bit number, `read` returns the number and, in the normal mode, resets it to zero. With `EFD_SEMAPHORE` each `read` takes exactly 1. Because it is a descriptor, `poll` and `epoll` can wait on it together with sockets and pipes, which makes it the standard way to wake an event loop from another thread or process. **`flock`** takes an advisory lock on an open file:

<!-- run: ./demos/sync.sh -->
```text
$ ./demos/sync.sh
counter mode: wrote 1 and 2, one read returned 3
second read: WouldBlock
semaphore mode: wrote 3, took 3 units of 1 each, then the read would block
lock held by the parent: the child's non-blocking flock gets EWOULDBLOCK
after the parent unlocked: the child's flock succeeds
```

The first block shows the two `eventfd` modes (the second read in counter mode would block, and says so with `EAGAIN`). The second block: the parent holds an exclusive `flock`; a child that opens the *same file separately* and tries a non-blocking exclusive lock gets `EWOULDBLOCK`; after the parent unlocks, a new child succeeds. Three properties to remember. The lock belongs to the *open file description*, so two separate `open`s of the same file conflict, even in one process. It is released when the last descriptor for that description is closed, including when the process dies: a crashed holder never leaves a lock behind. And it is **advisory**: it stops only programs that ask for it, and a program that never calls `flock` writes into the file regardless. A common use is a lock file that keeps a second copy of a daemon from starting.

## 14.9 Choosing

`bench` bounces one byte back and forth between a parent and a child 20,000 times over each mechanism (compiled `ReleaseSafe`, because timing a debug build says little). The numbers depend on the machine and on what else it is doing, so they are **not pinned** and you should not quote them; read the ordering and the rough ratios. One run, on a busy machine (other builds were running):

```text
$ ./zig-out/bin/bench
two pipes                     6399 ns per round trip
UNIX stream socketpair        5946 ns per round trip
UNIX datagram socketpair      8452 ns per round trip
two eventfds                  6151 ns per round trip
shared memory + futex         4226 ns per round trip
```

Reading it: everything that goes through the kernel costs a few microseconds per round trip (two system calls each way); the futex version was the cheapest in this run: a hand-over is one wake and one wait, and no data is copied. Do not choose a mechanism by these numbers alone. Choose by what the problem needs:

| You need | Use | Why |
|---|---|---|
| a stream from parent to child, or between pipeline stages | pipe | simplest, back-pressure for free |
| unrelated processes, one direction, a name | FIFO | a pipe in the file system |
| two-way conversation, message boundaries, who-is-calling, passing descriptors | UNIX domain socket | the general tool; also works with `epoll`; the same code can later switch to TCP |
| a lot of data, or a very hot path | shared memory + a lock or a lock-free structure | no copying; you own the synchronization |
| messages with priorities, between unrelated processes | POSIX message queue | priorities; otherwise a `SOCK_SEQPACKET` socket is easier |
| "something happened" with no data | `eventfd`, or a signal | `eventfd` composes with `epoll` and counts; a signal does not count |
| "only one instance may run", "I own this file now" | `flock` | released automatically when the holder dies |
| talking to another machine | TCP/UDP (Chapter 13) | the only one that crosses machines |

## 14.10 Cooperating processes: `workq`

The milestone puts several of the tools together. `workq` hashes a 1 MiB input in chunks, using N forked worker processes:

```text
                      ┌──────────────── memfd, 1 MiB, mapped by everybody ────────────────┐
                      │  chunk 0 │ chunk 1 │ chunk 2 │ ...                                │
                      └────────────────────────────────────────────────────────────────────┘
                         ^ read-only access, no copy
   master ──job (u32)──> worker 0 ──result (chunk, hash)──> master      one SOCK_SEQPACKET
   (epoll over all   ──> worker 1 ──────────────────────────>          socketpair per worker:
    result sockets)  ──> worker 2 ──────────────────────────>          messages, reliable, in order
```

The input is shared memory (nothing is copied to the workers); jobs and results are small messages over `SOCK_SEQPACKET` socketpairs (boundaries kept, so each `read` is exactly one job or one result); the master waits for all of them with `epoll` (Chapter 13). Each worker hashes its chunk with FNV-1a, 64 bits. The master hands a job to every idle worker, collects an answer, and hands out the next job: a worker that is fast gets more jobs (dynamic load balancing).

The interesting part is **failure**. A worker can die. The master notices through its socket: `epoll` reports the socket readable, and `read` returns 0 (end of stream), exactly as for a pipe. The master closes that worker's socket, puts the dead worker's job **back in the queue**, and carries on with the others. `--crash K` makes worker K die with its first job in hand:

<!-- run: ./demos/workq.sh -->
```text
$ ./demos/workq.sh
-- 3 workers, 5 chunks
chunk 00 0b4a9ed1f0f3a20c
chunk 01 040c1d4621b49057
chunk 02 84b68acf34e4bf39
chunk 03 5baeb07b5d8e9d00
chunk 04 41eee6acbbf77d55
combined xor 91b05f8f03da6d37
workers crashed: 0, jobs re-run: 0, workers that exited cleanly: 3
-- the same, and worker 1 dies with its first job
chunk 00 0b4a9ed1f0f3a20c
chunk 01 040c1d4621b49057
chunk 02 84b68acf34e4bf39
chunk 03 5baeb07b5d8e9d00
chunk 04 41eee6acbbf77d55
combined xor 91b05f8f03da6d37
workers crashed: 1, jobs re-run: 1, workers that exited cleanly: 2
-- one worker only, and it dies
workq: every worker died
exit status 1
```

The hashes are the same with or without the crash; only the last line differs. With a single worker that dies, there is nobody to re-run the job on, and the master fails loudly (status 1) instead of waiting forever. At the end the master tells the live workers to quit and `wait`s for every child, so none is left a zombie.

Two details worth a sentence each. The chunk boundaries: the last chunk takes the remainder, so a chunk count that does not divide 1 MiB still covers every byte. And the order of results: they arrive in any order, so the master stores each by its chunk number and prints in chunk order; that is what makes the output deterministic whatever the scheduling was.

## 14.11 How it is tested

- **Unit tests** (`zig build test`): the errno mapping, the FNV-1a hash against the published test vector for `a`, and that the chunk ranges tile the input exactly.
- **A model** (`fuzz_workq.py`): 48 configurations (1, 2, 4, 7 workers; 1, 5, 16, 64 chunks; no crash, worker 0 crashes, worker 1 crashes) compared with a Python model of the same formula. The model has an expectation about *when* a crash happens: worker K dies only if it is given a job, and at the start jobs go to workers 0, 1, ... in order, so with one chunk and `--crash 1` nothing dies (my first version of the model got this wrong and the test said so). **The control:** the same script with a deliberately wrong model (`FUZZ_BREAK=1`) must fail.
- **The demos** are pinned by the prose check. They are written so that they do not depend on timing: where timing matters (a child that dies "later", two children dying before the parent looks), the program sleeps with a margin of 50 to 150 ms, which makes a failure on a very overloaded machine possible but unlikely. If a pinned demo of this chapter fails once under load and passes on a second run, that is the reason.

What is **not** tested: more than a handful of processes, the behaviour under memory pressure, signals arriving at the worst moment (a handler running inside a library call: the chapter avoids the problem by doing nothing in handlers), and the shared-memory mutex on a processor with a weaker memory model than x86-64 (the atomics are written for any, but only x86-64 was run).

## 14.12 Guided exercises

1. **A bigger pipe.** `fcntl` has a command to change a pipe's capacity. Find it, raise a pipe to 1 MiB, fill it with non-blocking writes and report how much it took. What limits an unprivileged process?
2. **Three stages, and a leak.** Run `printf 'b\na\nb\n' | sort | uniq -c` with `pipeline`. Then change `pipeline` so that the parent does *not* close its copies of the pipe ends, and explain why the command now never ends.
3. **Unrelated processes, one descriptor.** Write a receiver that listens on a UNIX socket path and a sender that is a separate program (no `fork`): the sender opens a file and passes the descriptor to the receiver, which prints the file's content.
4. **How many messages?** Create a message queue with the default attributes, send 1-byte messages without blocking until `EAGAIN`, and compare the count with a system limit you find in `/proc/sys/fs/mqueue`.
5. **Signals without the danger.** Write a program in which a handler for `SIGUSR1` does nothing but `write` one byte to a pipe, and the main loop prints a line for each byte. Have a child send three signals.

## 14.13 Independent challenge

**A shared-memory ring buffer.** Two processes, a producer and a consumer, share a page holding a ring of 1,024 32-bit slots. The producer pushes 2,000,000 numbers, the consumer adds them up, the parent checks the sum. Neither side may spin: when the ring is empty (or full) the side must sleep in `futex_wait`, and the other side must wake it. Design the protocol so that a wake-up can never be lost, and say in your write-up what makes you believe it is right.

## 14.14 Documentation exercise

`man 7 pipe` makes a promise about writes of at most `PIPE_BUF` bytes. Find it, find `PIPE_BUF` on Linux, and write a program that tests the promise with two writers and one reader. Say what you cannot test.

## 14.15 Summary and what to carry forward

- Processes share nothing by default. Everything shared goes through the kernel: copied (pipes, sockets, queues), mapped (shared memory), signalled (signals) or named (FIFOs, locks).
- End of file on a pipe or socket arrives only when **every** descriptor of the other end is closed: after `fork`, each process closes what it does not use.
- A UNIX domain socket is the general local channel: two-way, boundaries if you ask, **peer credentials**, and **descriptor passing**.
- Shared memory is fast and gives you every hazard: a data race loses updates unpredictably; atomics fix one word, a mutex fixes a sequence, and the mutex underneath is a futex.
- Standard signals coalesce, real-time signals queue, a signal interrupts blocking calls, a handler may do almost nothing: read signals with `signalfd` and treat a `SIGCHLD` as "reap everything with `WNOHANG`".
- A cooperating system needs a plan for a member that **dies**: notice it (end of stream), recover (re-run the job), and fail loudly when recovery is impossible.
- Reusable here: `sys.zig` (extended), `fdpass.zig`'s `sendFd`/`recvFd`, the `signalfd` and `wait4(WNOHANG)` pattern of `signals.zig`, the `epoll` master loop of `workq.zig`. Chapter 15's supervisor uses all of them.
