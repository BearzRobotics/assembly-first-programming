# Chapter 15 — Services and Process Supervision

<!-- diagrams: 7 -->

**Prerequisites:** [Chapter 13](../13-networking/README.md) (`epoll`, the `sys.zig` layer) and [Chapter 14](../14-interprocess-communication/README.md) (pipes, UNIX sockets and `SO_PEERCRED`, `signalfd`, `SIGCHLD` and `wait4`, `fork`), [Book 2, Chapter 14](../../../book_002/chapters/14-system-and-library-interfaces/README.md) (`strace`). Book 3, Chapter 5 covers processes in general.

**By the end of this chapter you can:**
- Say what makes a program a *service* (background, no terminal, restarted when it dies, stopped politely) and write the classic daemonizing recipe.
- Start a program under your control: redirect its streams, give it its own process group, and avoid the signal-mask trap that makes `SIGTERM` disappear.
- Find out that a child has ended without polling, decode *how* it ended, and never leave a zombie.
- Implement restart policies with exponential backoff and a restart limit, and explain why each part is needed.
- Stop a service gracefully (`SIGTERM`, a timeout, then `SIGKILL`) and stop a group of services in reverse order.
- Capture a service's output line by line into one log, with the lines in the right order.
- Parse a configuration file with errors that name their line, and reload it without restarting what did not change.
- Offer a control interface on a UNIX socket that only the right user can use.
- Test a supervisor with real processes, including a failure the test must catch.

You will build **`zsup`**, a small supervisor (about 700 lines of Zig), its control client **`zsupctl`**, a configuration parser, and a set of test services. `zsup` is an **educational component**. It is not a replacement for systemd, OpenRC or runit, and the chapter says, in section 15.13, what those do that it does not.

## 15.1 What a service is

A program becomes a **service** when somebody depends on it running and nobody sits in front of it. A web server, a database, a log shipper: started at boot, run for weeks, expected to come back after a crash, asked to stop when the machine shuts down. Four needs follow, and they are this chapter's outline:

1. **Run in the background**, detached from any terminal (section 15.2).
2. **Start, watch and stop** it under control (15.3 to 15.6).
3. **Collect what it says**, because nobody is reading its terminal (15.7).
4. **Be told what to do**: a configuration, and commands while it runs (15.8 to 15.10).

A service passes through a small number of states. The supervisor's job is to move it between them correctly:

```text
                 start, or the restart timer fires
   ┌─────────┐ ───────────────────────────────────> ┌─────────┐
   │ stopped │                                      │ running │ ── exits by itself ──┐
   └─────────┘ <──── exited after we asked ──┐      └─────────┘   policy says restart│
        ^                                    │        │ stop: SIGTERM               v
        │                               ┌──────────┐ <┘                        ┌─────────┐
        │                               │ stopping │                           │ backoff │ ── timer ──> (running)
        │                               └──────────┘                           └─────────┘
        │                 no restart wanted, or too many restarts: ┌────────┐
        └──────────────────────────────────────────────────────────│ failed │
                                                                   └────────┘
```

(`failed` is where a service ends when it exited with an error and the policy will not or may not restart it: it stays there until somebody starts it by hand.)

## 15.2 Background processes and daemons

A shell can run a program in the background with `&`, but the program still belongs to the shell's **session** and **process group**, and to the terminal: close the terminal and the kernel sends `SIGHUP` to the session. A **daemon** breaks all those ties. The classic recipe has four steps, and each has a reason:

1. **`fork`; the parent exits.** The shell sees its command finish; the child is not a process group leader, which `setsid` needs.
2. **`setsid`.** A new session with no controlling terminal: a closed terminal can no longer signal us.
3. **`fork` again; the first child exits.** After `setsid` the process is a *session leader*, and a session leader that opens a terminal device can acquire it as its controlling terminal. The second fork leaves a process that is not a leader, so it never can.
4. **`chdir("/")`, `umask`, redirect the three standard streams** to `/dev/null` (or a log): do not hold a directory open that someone wants to unmount, do not inherit a stray umask, and do not keep a terminal open.

`daemonize` does exactly that, writes a pid file, reports facts about itself into a log, and stays alive until its pid file is removed so that a script can look at it:

<!-- listing: src/daemonize.zig:28-73 -->
```zig
pub fn main(init: std.process.Init) !void {
    var it = init.minimal.args.iterate();
    _ = it.next();
    const pidfile = it.next() orelse sys.exit(2);
    const logfile = it.next() orelse sys.exit(2);

    // 1. fork; the parent exits. The shell sees the command finish; the child is not a process group leader,
    //    which setsid needs (setsid fails with EPERM for a group leader).
    if (try sys.fork() != 0) sys.exit(0);
    // 2. a new session, with no controlling terminal: a Ctrl-C or a closed terminal can no longer reach us
    _ = try sys.check(linux.setsid());
    // 3. fork again; the first child exits. The daemon is no longer a session leader, so it can never acquire a terminal
    //    by opening one.
    if (try sys.fork() != 0) sys.exit(0);
    // 4. a directory that cannot be unmounted, a known umask, and the standard streams somewhere harmless
    _ = linux.chdir("/");
    _ = linux.syscall1(.umask, 0);
    const null_fd: i32 = @intCast(try sys.check(linux.open("/dev/null", .{ .ACCMODE = .RDWR }, 0)));
    const log: i32 = @intCast(try sys.check(linux.open(logfile.ptr, .{ .ACCMODE = .WRONLY, .CREAT = true, .TRUNC = true, .CLOEXEC = true }, 0o600)));
    _ = linux.dup2(null_fd, 0);
    _ = linux.dup2(log, 1);
    _ = linux.dup2(log, 2);

    const st = try selfStat();
    const pid = sys.getpid();
    sys.print("daemon: session leader: {}\n", .{st.session == pid});
    sys.print("daemon: own process group leader: {}\n", .{st.pgrp == pid});
    sys.print("daemon: session id is the pid of the first child, not ours: {}\n", .{st.session != pid and st.session > 1});
    sys.print("daemon: controlling terminal (tty_nr): {d}\n", .{st.tty_nr});
    var cwd: [64]u8 = undefined;
    const rc = linux.getcwd(&cwd, cwd.len);
    sys.print("daemon: working directory: {s}\n", .{if (linux.errno(rc) == .SUCCESS) std.mem.sliceTo(&cwd, 0) else "?"});

    var pidtxt: [32]u8 = undefined;
    const txt = try std.fmt.bufPrint(&pidtxt, "{d}\n", .{pid});
    const pf: i32 = @intCast(try sys.check(linux.open(pidfile.ptr, .{ .ACCMODE = .WRONLY, .CREAT = true, .TRUNC = true, .CLOEXEC = true }, 0o644)));
    _ = try sys.write(pf, txt);
    sys.close(pf);

    // stay alive until the pid file is removed (at most 10 s)
    for (0..500) |_| {
        if (linux.errno(linux.access(pidfile.ptr, linux.F_OK)) != .SUCCESS) break;
        sys.sleepMs(20);
    }
    sys.print("daemon: pid file gone, exiting\n", .{});
}
```

<!-- run: ./demos/daemon.sh -->
```text
$ ./demos/daemon.sh
the command returned; the daemon runs on
daemon: session leader: false
daemon: own process group leader: false
daemon: session id is the pid of the first child, not ours: true
daemon: controlling terminal (tty_nr): 0
daemon: working directory: /
ps: tty is '?'; the session id is the pid: no
the daemon exited when the pid file was removed
```

The log lines come from the daemon itself, reading `/proc/self/stat` (`man 5 proc`: after the *last* `)` come the state, the parent pid, the process group, the session and the terminal number). It is not a session leader, it is not a process group leader, its terminal number is 0, its directory is `/`. `ps` agrees from the outside: no terminal (`?`), and the session id is not the daemon's own pid but that of the first child. (What its *parent* is, `1` or a per-user "subreaper", depends on the machine, so the demo does not say.)

A **pid file** lets other programs find the daemon and tell whether it is alive. It is also fragile: a crash leaves it behind, and its pid may be reused by a stranger. Section 15.9 uses something better to answer "is one already running?".

Two modern notes. First, systemd and most container runtimes want services that stay in the **foreground**: they do the supervision, and a service that double-forks hides from them. The recipe above is for programs that must run without a supervisor. Second, `zsup --daemon` uses the recipe for itself and nothing else; the services it starts are never daemonized.

## 15.3 Starting a service

Starting a service is `fork` and `execve` (as in Chapter 14's `pipeline`), plus several details that a hurried version forgets. This is `spawn`; read the child branch, which is the part with the traps:

<!-- listing: src/zsup.zig:100-163 -->
```zig
fn spawn(idx: usize) void {
    const s = &services[idx];
    const fds = sys.pipe() catch {
        logLine("zsup: {s}: cannot create a pipe", .{nameOf(s)});
        s.state = .failed;
        return;
    };
    const pid = sys.fork() catch {
        logLine("zsup: {s}: fork failed", .{nameOf(s)});
        sys.close(fds[0]);
        sys.close(fds[1]);
        s.state = .failed;
        return;
    };
    if (pid == 0) {
        // ---- the child: become the service. Only system calls from here to execve.
        _ = linux.setpgid(0, 0); // its own process group: a Ctrl-C aimed at the supervisor does not hit it
        const empty = linux.sigemptyset();
        _ = linux.sigprocmask(linux.SIG.SETMASK, &empty, null); // the supervisor blocks signals for signalfd; the mask is
        // inherited across fork AND execve, so without this reset the service would never see SIGTERM
        const dflt: linux.Sigaction = .{ .handler = .{ .handler = linux.SIG.DFL }, .mask = linux.sigemptyset(), .flags = 0 };
        _ = linux.sigaction(.PIPE, &dflt, null); // and the supervisor ignores SIGPIPE; ignored signals stay ignored across execve
        const devnull = linux.open("/dev/null", .{ .ACCMODE = .RDONLY }, 0);
        if (linux.errno(devnull) == .SUCCESS) _ = linux.dup2(@intCast(devnull), 0);
        _ = linux.dup2(fds[1], 1);
        _ = linux.dup2(fds[1], 2);
        var argv: [config.max_args + 1]?[*:0]const u8 = @splat(null);
        var argbuf: [512:0]u8 = undefined;
        var n: usize = 0;
        var off: usize = 0;
        var words = std.mem.tokenizeAny(u8, s.spec.command, " \t");
        while (words.next()) |w| {
            if (off + w.len + 1 > argbuf.len or n == config.max_args) break;
            @memcpy(argbuf[off..][0..w.len], w);
            argbuf[off + w.len] = 0;
            argv[n] = @ptrCast(&argbuf[off]);
            off += w.len + 1;
            n += 1;
        }
        var path: [512:0]u8 = undefined;
        const exe = if (argv[0]) |a| findExe(std.mem.span(a), &path) else null;
        if (exe) |e| {
            _ = linux.execve(e, @ptrCast(&argv), envp);
        }
        sys.eprint("zsup: cannot execute '{s}'\n", .{s.spec.command});
        sys.exit(127);
    }
    sys.close(fds[1]);
    // the read end must not block: drainOutput reads until EAGAIN, and one quiet service must not freeze the supervisor
    const fl = linux.fcntl(fds[0], linux.F.GETFL, 0);
    _ = linux.fcntl(fds[0], linux.F.SETFL, fl | @as(usize, @as(u32, @bitCast(linux.O{ .NONBLOCK = true }))));
    s.logfd = fds[0];
    s.pid = pid;
    s.pidfd = if (sys.check(linux.pidfd_open(pid, 0))) |fd| @intCast(fd) else |_| -1;
    s.state = .running;
    s.started_at = sys.nowMs();
    s.deadline = null;
    s.line_len = 0;
    var lev: linux.epoll_event = .{ .events = linux.EPOLL.IN, .data = .{ .u64 = tag(.log, idx) } };
    _ = linux.epoll_ctl(epfd, linux.EPOLL.CTL_ADD, s.logfd, &lev);
    var pev: linux.epoll_event = .{ .events = linux.EPOLL.IN, .data = .{ .u64 = tag(.pidfd, idx) } };
    if (s.pidfd >= 0) _ = linux.epoll_ctl(epfd, linux.EPOLL.CTL_ADD, s.pidfd, &pev);
    if (verbose) logLine("zsup: {s}: started (pid {d})", .{ nameOf(s), pid }) else logLine("zsup: {s}: started", .{nameOf(s)});
}
```

- **Its own process group** (`setpgid(0, 0)`): a Ctrl-C meant for the supervisor goes to the foreground process group of the terminal and does not reach the services; the supervisor shuts them down in order instead.
- **The signal mask must be reset.** The supervisor blocks `SIGTERM`, `SIGINT` and `SIGHUP` so that it can read them from a `signalfd`. A forked child inherits the mask, and so does the program it `execve`s: it would start with `SIGTERM` *blocked* and never see the polite request to stop. This is the classic bug, and it is easy to show without any supervisor at all: a program blocks `SIGTERM` and then `exec`s `sleep`; the signal is sent, and the process is still there.

<!-- run: ./demos/sigmask.sh -->
```text
$ ./demos/sigmask.sh
still running after SIGTERM: the blocked mask survived execve
```

  The same holds for ignored signals: the supervisor ignores `SIGPIPE` (a client that vanishes must not kill it), and an **ignored** signal also stays ignored across `execve`, while a *handled* one is reset to the default. So the child sets `SIGPIPE` back to default before the exec.
- **Standard input from `/dev/null`**, standard output and error **into one pipe** whose other end the supervisor reads (section 15.7).
- **No shell.** The command line is split on blanks and executed directly. There is no quoting, no `$VARIABLE`, no pipe in a `command`: a restriction, and also a security property, because nothing in the configuration is ever interpreted by a shell.
- **Everything between `fork` and `execve` is system calls.** As in Chapter 14, the child must not rely on the allocator or any buffered state of the parent's runtime.

If `execve` fails (the file does not exist), the child prints a message into the pipe (so it appears in the log) and exits with status 127, the conventional "command not found".

## 15.4 Knowing that a child ended

A supervisor must learn about the death of a child promptly, and must reap it: until the parent calls `wait`, the dead child stays in the process table as a **zombie** (exercise 5 shows one in `/proc`). Chapter 14 used `SIGCHLD` plus a `wait4(-1, WNOHANG)` loop, and showed why: two deaths can arrive as one signal. `zsup` uses the newer tool instead: a **pidfd**, a file descriptor that refers to one process.

`pidfd_open(pid)` returns it, and it has three properties that make it a better fit:

- It becomes **readable when the process exits**, so it goes into the same `epoll` set as everything else. No signal, no handler, no coalescing: one descriptor per service, one event per exit.
- It stays readable until the parent has waited for the child.
- `pidfd_send_signal(pidfd, sig)` signals *that process* and nothing else. A bare `kill(pid, sig)` has a race: if the child has exited and been reaped, the pid can be given to an unrelated process, and the signal goes to a stranger. With a pidfd the call fails with `ESRCH` instead. (The documentation exercise checks both properties.)

When the pidfd fires, `onExit` does the bookkeeping:

<!-- listing: src/zsup.zig:231-290 -->
```zig
fn onExit(idx: usize) void {
    const s = &services[idx];
    var status: i32 = 0;
    _ = linux.wait4(s.pid, &status, 0, null); // reap it: a zombie is an exited process nobody has waited for
    _ = drainOutput(s); // whatever it wrote before it died comes before the report of its death
    closeOutput(idx);
    _ = linux.epoll_ctl(epfd, linux.EPOLL.CTL_DEL, s.pidfd, null);
    sys.close(s.pidfd);
    s.pidfd = -1;
    s.pid = 0;
    const st: u32 = @bitCast(status);
    const exited = linux.W.IFEXITED(st);
    const code: u8 = if (exited) linux.W.EXITSTATUS(st) else 0;
    const sig: u32 = if (exited) 0 else @intCast(@backingInt(linux.W.TERMSIG(st)));
    if (exited) {
        setLast(s, "exit({d})", .{code});
        logLine("zsup: {s}: exited with status {d}", .{ nameOf(s), code });
    } else {
        setLast(s, "signal({d})", .{sig});
        logLine("zsup: {s}: killed by signal {d}", .{ nameOf(s), sig });
    }
    const now = sys.nowMs();

    if (s.state == .stopping) { // we asked for this
        s.state = .stopped;
        s.deadline = null;
        s.failures = 0;
        logLine("zsup: {s}: stopped", .{nameOf(s)});
        if (s.remove_after_stop) return release(idx);
        if (s.restart_after_stop and !shutting_down) {
            s.restart_after_stop = false;
            spawn(idx);
        }
        return;
    }
    // it ended by itself
    if (now - s.started_at >= s.spec.stable_ms) s.failures = 0; // it ran long enough to count as healthy
    const failed = !(exited and code == 0);
    const want = switch (s.spec.restart) {
        .no => false,
        .on_failure => failed,
        .always => true,
    };
    if (shutting_down or !want) {
        s.state = if (failed) .failed else .stopped;
        if (!shutting_down) logLine("zsup: {s}: not restarting (restart = {s})", .{ nameOf(s), @tagName(s.spec.restart) });
        return;
    }
    pruneRecent(s, now);
    if (s.n_recent >= s.spec.max_restarts) {
        s.state = .failed;
        logLine("zsup: {s}: giving up: {d} restarts within {d} ms", .{ nameOf(s), s.n_recent, s.spec.window_ms });
        return;
    }
    const delay = restartDelay(s);
    s.failures += 1;
    s.state = .backoff;
    s.deadline = now + delay;
    logLine("zsup: {s}: restarting in {d} ms", .{ nameOf(s), delay });
}
```

Three things to notice. `wait4(pid, ...)` reaps exactly this child. `drainOutput` runs **before** the exit is logged: whatever the service wrote before it died is already in the pipe, and printing the death first would put the lines in the wrong order. And the status word is decoded: `WIFEXITED` and `WEXITSTATUS` for a normal exit, `WIFSIGNALED` and `WTERMSIG` for a death by signal, which a shell would flatten into "128 + signal" (exercise 1).

## 15.5 Restart policies

When a service dies *by itself*, there are three possible policies, `restart = no | on-failure | always`:

| Policy | Exit 0 | Exit non-zero, or a signal |
|---|---|---|
| `no` | `stopped` | `failed` |
| `on-failure` (the default) | `stopped` | restart |
| `always` | restart | restart |

A rule for restarting is not enough. A service that dies at once, every time, would be restarted thousands of times a second: a **crash loop** that burns the CPU, fills the log and, for a service that holds a lock or a port, makes things worse. Two mechanisms contain it:

- **Backoff.** The delay before a restart doubles with every *consecutive* failure (`backoff_ms`, 2x, 4x, ... up to `backoff_max_ms`). A run that lasts at least `stable_ms` counts as healthy and starts the sequence again.
- **A limit.** At most `max_restarts` restarts within `window_ms`; after that the service is `failed` and the supervisor stops trying, and says so.

<!-- listing: src/zsup.zig:224-229 -->
```zig
fn restartDelay(s: *const Service) u64 {
    var d: u64 = s.spec.backoff_ms;
    var i: u32 = 0;
    while (i < s.failures and d < s.spec.backoff_max_ms) : (i += 1) d *|= 2;
    return @min(d, s.spec.backoff_max_ms);
}
```

```text
   exit 1                exit 1                  exit 1                         exit 1
     │   100 ms            │      200 ms           │          400 ms              │       800 ms
 ────●────────────────────>●──────────────────────>●─────────────────────────────>●───────────────────────> ...
   start 1              start 2                  start 3                       start 4              until max_restarts
        (each wait is at least doubled: backoff_ms = 100, backoff_max_ms = 1000)
```

Two demos. The first has a service that exits with status 3 after 30 ms, `restart = on-failure`, `max_restarts = 2`, and a second service that just ticks three times and exits; the log is shown one service at a time (the order *between* services depends on timing, the order within a service does not):

<!-- run: ./demos/crashy.sh -->
```text
$ ./demos/crashy.sh
--- the log of crashy
zsup: crashy: started
[crashy] starting, will exit with 3 after 30 ms
zsup: crashy: exited with status 3
zsup: crashy: restarting in 50 ms
zsup: crashy: started
[crashy] starting, will exit with 3 after 30 ms
zsup: crashy: exited with status 3
zsup: crashy: restarting in 100 ms
zsup: crashy: started
[crashy] starting, will exit with 3 after 30 ms
zsup: crashy: exited with status 3
zsup: crashy: giving up: 2 restarts within 10000 ms
--- the log of tick
zsup: tick: started
[tick] tick tick 1
[tick] tick tick 2
[tick] tick tick 3
zsup: tick: exited with status 0
zsup: tick: not restarting (restart = no)
--- status
tick       stopped  restarts=0 last=exit(0)
crashy     failed   restarts=2 last=exit(3)
```

Started three times in all (the first start and two restarts), the waits 50 ms and then 100 ms (`backoff_ms = 50` doubled), then `giving up` and the state `failed`. The tick service shows the other half: its exit with status 0 under `restart = no` is `stopped`, not `failed`.

The second demo checks the doubling itself on a service that exits at once. It prints only whether each wait was *at least* the planned one, because real waits are the plan plus scheduling delay and the exact numbers differ from run to run:

<!-- run: ./demos/backoff.sh -->
```text
$ ./demos/backoff.sh
wait before restart 1: at least 100 ms: yes
wait before restart 2: at least 200 ms: yes
wait before restart 3: at least 400 ms: yes
wait before restart 4: at least 800 ms: yes
started 5 times in all
zsup: flaky: giving up: 4 restarts within 10000 ms
```

## 15.6 Stopping a service

**Stopping** is a conversation: ask politely (`SIGTERM`, which a program can catch and use to finish its work), wait a limited time (`stop_timeout_ms`), and only then insist (`SIGKILL`, which cannot be caught). `beginStop` sends the first, a timer sends the second. The demo has one service that handles `SIGTERM` and one that ignores it:

<!-- run: ./demos/stop.sh -->
```text
$ ./demos/stop.sh
ok: stopping polite
ok: stopping stubborn
zsup: polite: started
[polite] polite ready
zsup: polite: stopping (SIGTERM)
[polite] polite: got SIGTERM, cleaning up
zsup: polite: exited with status 0
zsup: polite: stopped
zsup: stubborn: started
[stubborn] stubborn: ignoring SIGTERM
zsup: stubborn: stopping (SIGTERM)
zsup: stubborn: did not stop within 200 ms: SIGKILL
zsup: stubborn: killed by signal 9
zsup: stubborn: stopped
polite     stopped  restarts=0 last=exit(0)
stubborn   stopped  restarts=0 last=signal(9)
```

`polite` cleaned up and exited with status 0 (about 20 ms); `stubborn` ignored `SIGTERM` for the 200 ms it was given and was then killed: its last result is `signal(9)`. Note what the supervisor logs for each: that it *asked*, that the exit followed, and, for the second, that it had to escalate. That trail is what an operator reads at three in the morning.

Two limits of what `zsup` does here, both left as exercises or notes:

- **Only the service's main process is signalled.** A service that starts helpers (a shell script, a web server with worker processes) leaves them running when the leader is stopped. Exercise 2 shows it and fixes it with a signal to the whole **process group**, which `spawn` created for exactly this reason (`kill(-pid, sig)`); a cgroup, which is what systemd uses, is the complete answer.
- **A `restart` command is a stop followed by a start**: `restart_after_stop` is set before `beginStop`, and `onExit` starts the service again when it finds the flag.

## 15.7 Logging

Nobody reads a service's terminal, so the supervisor collects what it writes. Standard output and standard error go into **one pipe per service** (so the lines of the two streams arrive in the order they were written). The supervisor's end is non-blocking and registered in `epoll`; `drainOutput` reads whatever is there, cuts it into lines, and writes each as `[service] line` to the log. A final line without a newline is emitted when the pipe closes; a line longer than the buffer is cut.

My first version forgot to make the read end non-blocking. `drainOutput` reads until it is told `EAGAIN`, so on a blocking descriptor it simply waited for more input from the first service, and the supervisor froze after three log lines with nothing else wrong: no crash, no error, no message. The fix is the `fcntl` call in `spawn`, and the lesson is in the demos above: a single-threaded event loop must never block, and any descriptor it reads must be non-blocking.

The supervisor's own events go through the same function with the prefix `zsup:`. `--timestamps` adds the milliseconds since the start (the tests use it to check the backoff). `--log FILE` appends to a file; without it everything goes to standard output.

## 15.8 Configuration

A supervisor needs to be told what to run. The file format is small:

```text
# a comment
[service web]
command         = /usr/bin/python3 -m http.server 8080
restart         = on-failure
max_restarts    = 3
backoff_ms      = 100
stop_timeout_ms = 1000
```

<!-- listing: src/config.zig:23-38 -->
```zig
pub const Spec = struct {
    name: []const u8,
    command: []const u8,
    restart: Policy = .on_failure,
    max_restarts: u32 = 3,
    window_ms: u32 = 10_000,
    backoff_ms: u32 = 100,
    backoff_max_ms: u32 = 2_000,
    stable_ms: u32 = 1_000,
    stop_timeout_ms: u32 = 1_000,

    /// True if a running service with the old spec must be restarted to match the new one.
    pub fn needsRestart(old: Spec, new: Spec) bool {
        return !std.mem.eql(u8, old.command, new.command);
    }
};
```

`parse` is a **pure function**: text in, a list of specs or the first error with its line number out. There is no process, no file and no global in it, so it is tested with a few lines of text and no supervisor. The unit tests check a complete file and then **every kind of error**: a setting before any section, a duplicate service, an unknown key, a non-number, a missing command, a malformed header. Each must name the right line. (The test found a bug of mine on its first run: the duplicate-name check looked only at services already finished and missed the one being read, so `[service a]` followed by another `[service a]` was accepted.)

Parsing errors matter more than they look. A supervisor that starts with a half-understood file may run the wrong programs; one that reloads a broken file and keeps going with garbage is worse. So `zsup` refuses a bad file entirely: at start-up it exits, and on a **reload** it keeps the old configuration, says why in the log, and answers `error` to the command. The reload applies what changed and leaves the rest alone:

- a service that is no longer in the file is stopped and removed;
- a service that is new is started;
- a service whose **command** changed is restarted (`needsRestart`); any other setting is just updated for the next time it matters (exercise 3).

<!-- run: ./demos/reload.sh -->
```text
$ ./demos/reload.sh
--- reload with a changed a, b removed, c added
ok: reloaded
a          running  restarts=0 last=exit(0)
c          running  restarts=0 last=-
--- reload with a mistake in the file
error: reload failed (see the log); the old configuration stays
zsup: conf: line 3: restart must be no, on-failure or always
a          running  restarts=0 last=exit(0)
c          running  restarts=0 last=-
--- the lines about a and b
zsup: a: started
zsup: a: command changed, restarting
zsup: a: stopping (SIGTERM)
[a] a-v1: got SIGTERM, cleaning up
zsup: a: exited with status 0
zsup: a: stopped
zsup: a: started
zsup: b: started
zsup: b: removed from the configuration
zsup: b: stopping (SIGTERM)
[b] b: got SIGTERM, cleaning up
zsup: b: exited with status 0
zsup: b: stopped
```

`a` (command changed) was stopped and started again with the new command; `b` (removed) was stopped; `c` (new) was started. Then the broken file: the log says `line 3: restart must be no, on-failure or always`, the reply is an error, and `a` and `c` are still running with the old settings.

Reload is triggered by the command `zsupctl reload` or by `SIGHUP`, the traditional "re-read your configuration" signal.

## 15.9 The control socket

A running supervisor must accept commands: `status`, `start NAME`, `stop NAME`, `restart NAME`, `reload`, `shutdown`. `zsup` listens on a UNIX domain socket (Chapter 14); each connection carries one line and gets one reply, and `zsupctl` is the client (its `wait NAME STATE` polls `status`, which is what the tests use instead of sleeping). Three details are worth a paragraph, because they are the ones that go wrong:

- **Who may command it?** Anyone who can connect. The socket file is created under `umask 077`, so its mode is `700`, and the server also asks the kernel who is calling (`SO_PEERCRED`, Chapter 14) and answers `permission denied` to any other user id. Both checks: the file mode is the first fence, the credentials the second.
- **Is one already running?** A second supervisor on the same socket must not steal it. `bindControl` first tries to *connect*: if that works, somebody is listening and it refuses (`another zsup is running`); if the connection is refused, the file is **stale** (left by a crash) and it is removed and replaced. A pid file cannot answer this reliably; a socket can, because the kernel removes the listener when its process dies even though the file stays.

<!-- listing: src/zsup.zig:560-575 -->
```zig
fn bindControl(path: []const u8) !i32 {
    var a: linux.sockaddr.un = .{ .path = @splat(0) };
    if (path.len >= a.path.len) return error.Invalid;
    @memcpy(a.path[0..path.len], path);
    const len: u32 = @intCast(@sizeOf(linux.sa_family_t) + path.len + 1);
    // is somebody already listening? then this is a second supervisor: refuse. A refused connection means a stale file.
    const probe: i32 = @intCast(try sys.check(linux.socket(linux.AF.UNIX, linux.SOCK.STREAM | linux.SOCK.CLOEXEC, 0)));
    defer sys.close(probe);
    if (linux.errno(linux.connect(probe, &a, len)) == .SUCCESS) return error.AddressInUse;
    _ = linux.unlink(@ptrCast(&a.path));
    const fd: i32 = @intCast(try sys.check(linux.socket(linux.AF.UNIX, linux.SOCK.STREAM | linux.SOCK.CLOEXEC | linux.SOCK.NONBLOCK, 0)));
    _ = linux.syscall1(.umask, 0o077); // (no wrapper in std.os.linux 0.17.1) the socket file gets mode 0777 & ~077 = 0700: nobody else may connect
    _ = try sys.check(linux.bind(fd, @ptrCast(&a), len));
    _ = try sys.check(linux.listen(fd, 8));
    return fd;
}
```

<!-- run: ./demos/second.sh -->
```text
$ ./demos/second.sh
--- a second supervisor on the same socket
zsup: cannot use the control socket TMP/ctl: AddressInUse (another zsup is running)
status 1
--- a stale socket file (nobody listening)
s
the new supervisor took over the stale name and started web: 1
ok: shutting down
```

- **A command is data from outside.** The reply buffer is bounded, the line buffer is bounded (a line that never ends drops the connection), and an unknown command is an error, not a crash.

## 15.10 The event loop, and shutdown

Everything above runs in one thread, in one `epoll` loop; this is what it watches:

```text
                         ┌────────────────────────── epoll_wait (timeout = next deadline) ─────────────────┐
                         │                                                                                 │
   signalfd ───────────> │ SIGTERM, SIGINT -> begin shutdown      SIGHUP -> reload                         │
   control listener ───> │ accept a client                                                                 │
   control clients ────> │ read one line, run the command, reply, close                                    │
   each service: pipe ─> │ read output, split into lines, log them                                         │
   each service: pidfd > │ it exited: reap, decode, log, apply the restart policy                          │
   (no fd) deadlines ──> │ backoff over: start again;  stop timeout over: SIGKILL                          │
                         └─────────────────────────────────────────────────────────────────────────────────┘
```

Timers are not file descriptors here: each service has an optional `deadline` (when to restart, or when to escalate to `SIGKILL`), and the loop's `epoll_wait` timeout is the nearest one. No thread sleeps, so a stop that takes 200 ms never delays the log of another service.

**Shutdown** (on `SIGTERM`, `SIGINT` or the `shutdown` command) stops the services **one at a time, newest first**, waiting for each to be gone before asking the next. The order matters when services depend on each other: the web server (started last) stops before the application server it calls, which stops before the database. `zsup` has no dependency declarations: the order of the file *is* the dependency order, and that is the first thing a real service manager replaces with something better.

<!-- run: ./demos/order.sh -->
```text
$ ./demos/order.sh
--- start order
zsup: db: started
zsup: app: started
zsup: web: started
ok: shutting down
--- stop order
zsup: web: stopping (SIGTERM)
zsup: app: stopping (SIGTERM)
zsup: db: stopping (SIGTERM)
zsup: all services stopped, bye
```

## 15.11 The supervisor as a daemon

`zsup --daemon --pidfile P --log L --socket S CONFIG` daemonizes with the recipe of section 15.2 after it has checked everything that can fail at start-up (it binds the control socket first, so a refusal is reported on the terminal, while there still is one). Because the recipe changes the directory to `/`, `--daemon` requires absolute paths and says so. The demo starts it, queries it, and stops it:

<!-- run: ./demos/daemon_mode.sh -->
```text
$ ./demos/daemon_mode.sh
zsup --daemon returned with status 0
controlling terminal: '?'
socket file mode: 700
web        running  restarts=0 last=-
ok: shutting down
daemon gone
pid file removed
zsup: all services stopped, bye
```

`zsup --daemon` returned at once with status 0; the daemon has no terminal; the socket's mode is `700`; the pid file and the process are both gone after `shutdown`, and the last log line is the supervisor's own goodbye.

## 15.12 How it is tested

- **Unit tests** (`zig build test`): the configuration parser (a complete file, every error with its line), the restart delay (100, 200, 400, 800, then capped at 1000), and the event tags.
- **Scenario tests with real processes** (`test_zsup.py`): output capture and ordering; the restart policy for every combination of policy and exit status (six cases, with the exact number of starts and the final state); a graceful stop against a stubborn service that must take at least the timeout; reload (add, remove, change, and a broken file that must change nothing); shutdown order; the permissions of the socket; a second supervisor being refused; daemon mode (no terminal, not a session leader, the pid file and process gone after shutdown); and **forty random `start`/`stop`/`restart` commands** on three services, each followed by waiting for the state a model predicts. **The control:** the same file with `TEST_BREAK=1`, which changes one expectation (`on-failure` with exit status 0 "should" restart); `make test` requires that run to *fail*.
- **The prose check** runs the demos of this chapter.

Timing: the tests wait for *states* (`zsupctl wait`), never for a fixed time, except where the time is the point (the backoff must be at least the planned delay; the unresponsive service must live at least its timeout). A heavily loaded machine makes things slower, not wrong, so those checks have only lower bounds.

What is **not** tested: more than a few services, services that produce megabytes of output, a service that closes its output and keeps running, a very long list of restarts (the window keeps the last 32), `pidfd_open` failing (the supervisor would never notice the exit: a real one would fall back to `SIGCHLD`), and anything as root.

## 15.13 What real service managers do that this one does not

`zsup` is deliberately small. So that nobody takes it for more: systemd and its relatives add **dependencies and readiness** (`After=`, `Requires=`, a service telling the manager that it is *ready*, not just started), **resource control** with cgroups (the complete answer to helper processes and runaway memory), **socket activation** (the manager holds the listening socket and starts the service on the first connection, so services start in parallel without ordering), **privilege dropping** and sandboxing per service, **timers and one-shot jobs**, log storage with structure and rotation, and being **process 1** (reaping every orphan on the machine and surviving everything). OpenRC and runit make different trade-offs, runit being the nearest to this chapter's design: one tiny supervisor per service, restart on exit, nothing else. Read their documentation after this chapter; you will recognise every concept.

## 15.14 Guided exercises

1. **How did it end?** Write a program that runs a command and reports whether it exited (with which status) or was killed (by which signal). Try `sh -c 'exit 7'` and `sh -c 'kill -9 $$'`.
2. **The helper that survives.** Start a service whose script starts a background helper, stop the service, and show that the helper is still running. Change the supervisor so that it is not.
3. **Reload and limits.** Start a service that ignores `SIGTERM` with a long `stop_timeout_ms`, change only that setting and reload. Does the service restart? When you stop it, which timeout applies?
4. **Zero restarts.** Predict what `max_restarts = 0` does with `restart = on-failure`; then run it.
5. **A zombie.** Write a program whose child exits at once and which does not wait; show that the child is still in `/proc` in state `Z`, then reap it and show that it is gone.

## 15.15 Independent challenge

**Log rotation.** A log file that grows for ever fills the disk, so something moves it aside (`mv zsup.log zsup.log.1`) and expects the program to start a new one. Add a `rotate` command to the control socket that reopens the log file. Explain why moving the file alone does not make the supervisor write to a new one, and what the correct order of operations is for the tool that rotates.

## 15.16 Documentation exercise

`man 2 pidfd_open` makes two promises about the descriptor: when it becomes readable, and what happens when it is used after the process is gone. Find them and write a program that checks both.

## 15.17 Summary and what to carry forward

- A service is a program somebody depends on and nobody watches: it runs in the background, is restarted when it dies, is stopped politely, and its output is collected.
- The daemon recipe (fork, `setsid`, fork, `chdir`, `umask`, streams) exists to drop the terminal and the session; modern managers prefer services that stay in the foreground.
- When starting a child, reset the **signal mask** (it survives `execve`), put it in its own **process group**, and give it `/dev/null` and a pipe for its streams.
- Use a **pidfd** to know that a child ended (readable on exit, no coalescing) and to signal it without the pid-reuse race; always reap, and always decode the status.
- A restart policy needs **backoff** and a **limit**, or one bug becomes a crash loop. Stop with `SIGTERM`, a timeout, then `SIGKILL`; stop in **reverse** order.
- A single-threaded loop must never block: non-blocking descriptors, deadlines instead of sleeps, and every event handled quickly.
- Parse configuration as a pure function with errors that name the line; on reload, keep the old configuration if the new one is bad.
- A control socket is a security boundary: file mode, peer credentials, a bounded protocol, and a connect-before-bind check for "already running".
- **A known bug, left in on purpose.** `zsup` as printed here hangs forever if it receives `SIGTERM` while a service is waiting out its restart backoff: the shutdown loop waits for an event that cannot come. Chapter 15's own tests do not cover it; the acceptance suite of Chapter 32 finds it (Chapter 32, exercise 3, with a fix as a patch). Finding a bug in code you wrote yourself, with a test you wrote later, is the point of a test suite.
- **For Project 2** (the userspace supervisor): `zsup`, `zsupctl` and `config.zig` are the starting point. What the project adds is on its list: readiness and dependencies, resource limits, and a test suite of your own.
