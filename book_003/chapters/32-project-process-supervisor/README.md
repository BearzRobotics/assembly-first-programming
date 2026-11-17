# Chapter 32 — Project 2: A Userspace Process Supervisor

<!-- diagrams: 5 -->

**Prerequisites:** [Chapter 5](../05-processes-and-threads/README.md) (`fork`, `execve`, `wait`), [Chapter 14](../14-interprocess-communication/README.md) (pipes, signals, `signalfd`) and above all [Chapter 15](../15-services-and-process-supervision/README.md), whose `zsup` this project is a smaller, differently built cousin of. [Chapter 31](../31-project-unix-utility-suite/README.md) introduced the acceptance-harness pattern used here: a specification, a suite that runs any implementation, and controls the suite must reject. Chapters 21 to 30 of this book are not required.

**By the end of this project you can:**
- Build a service manager that starts, watches, restarts, stops and reloads processes, and says what it is doing in a log.
- Choose between ways to learn that a child has ended, and say what each one costs.
- Write acceptance tests for a program whose behaviour is *events in time*, without writing tests that depend on sleeping for the right number of milliseconds.
- Use those tests to find bugs in a supervisor, including bugs in the one you were taught from.

## 32.1 The brief

Build **a supervisor** in Zig 0.17.1. It is started as

```text
SUPERVISOR [--log LOGFILE] CONFIG
```

and does what a small service manager does: it reads a configuration, starts the services it names, notices when they end, restarts them by policy, collects what they print into one log, stops them politely at shutdown, and can load a changed configuration without restarting everything. It is an **educational component**, not a replacement for systemd, OpenRC or runit; Chapter 15 says, in its section 15.13, what those do that this does not.

Requirements:

1. **The interface of section 32.2**: command line, configuration, log lines, signals, exit status. The acceptance tests (section 32.4) check it.
2. **Your own code for the process work**: `fork`, `execve`, pipes, signals, waiting. The configuration parser and the system-call layer of Chapter 15 may be used (the reference does).
3. **Tests**: your own unit tests, and the acceptance suite, which you run against your supervisor and against Chapter 15's.
4. **A design note**, one page: how your supervisor learns about children, what it does when two things happen at once, and one thing it does not handle.

The reference is `src/minisup.zig`, 496 lines (section 32.5). Plan about two weeks of evenings.

## 32.2 The interface

**Configuration** is Chapter 15's format. A file of `[service NAME]` sections with `key = value` lines; `#` starts a comment:

| Key | Default | Meaning |
|---|---|---|
| `command` | (required) | program and arguments separated by blanks, no quoting; a name without `/` is searched in `/usr/local/bin:/usr/bin:/bin` |
| `restart` | `on-failure` | `no`, `on-failure` (exit status not 0, or killed by a signal) or `always` |
| `max_restarts` | 3 | give up when this many restarts happened within `window_ms` |
| `window_ms` | 10000 | the window for `max_restarts` |
| `backoff_ms` | 100 | wait before the first restart; doubled after each consecutive failure |
| `backoff_max_ms` | 2000 | the largest wait |
| `stable_ms` | 1000 | a run at least this long counts as healthy: the backoff starts over |
| `stop_timeout_ms` | 1000 | after `SIGTERM`, wait this long, then send `SIGKILL` |

**The log** is a file opened for appending (standard output if `--log` is missing), one `write` per line. Two kinds of line, and nothing else:

- a service's output: `[NAME] TEXT`, one per line of its standard output or standard error; a last line without a newline is kept;
- the supervisor's own events, which start with its file name and a colon (`minisup: ` here; the tests take it from the file name, or from `--prefix`):

| Line | When |
|---|---|
| `P: NAME: started` | the service was started (also after a restart) |
| `P: NAME: exited with status N` / `killed by signal N` | the service ended |
| `P: NAME: restarting in D ms` | a restart is scheduled; D doubles as `backoff_ms`, `2x`, `4x`... up to `backoff_max_ms` |
| `P: NAME: not restarting (restart = POLICY)` | it ended and the policy says no |
| `P: NAME: giving up: N restarts within W ms` | the limit was reached |
| `P: NAME: stopping (SIGTERM)` / `stopped` | the supervisor asked it to stop / it has stopped |
| `P: NAME: did not stop within T ms: SIGKILL` | the timeout ran out |
| `P: SIGHUP: reloading` | a reload began |
| `P: signal N: shutting down` and, last, `P: all services stopped, bye` | shutdown |

**Processes.** Services start in the order of the file. A service has its standard input at `/dev/null`, its standard output and error in the supervisor's pipe, its own process group, and the default disposition of every signal (the supervisor's signal mask and `SIGPIPE` setting are not inherited). A command that cannot be executed ends with status 127.

**Signals.** `SIGTERM` and `SIGINT` stop the services **one at a time, the newest first**, each with `SIGTERM` and then, after `stop_timeout_ms`, `SIGKILL`; a service waiting for a restart is simply cancelled; the supervisor exits with status 0. `SIGHUP` reloads the configuration: a new service starts, a removed one is stopped, a service whose `command` changed is restarted, any other is left alone; a configuration with an error is refused, the old one stays, and the supervisor says so in the log.

**Exit status.** 0 after a shutdown; 1 if the configuration is bad at start (nothing is started); 2 for a usage error.

## 32.3 Design milestones

| # | Milestone | You know it is done when |
|---|---|---|
| M1 | Start one service with its output in the log | `output`, `stdin-and-group` pass |
| M2 | Notice that it ended; report how | `restart-no`, `not-found`, `no-zombies`, `killed-by-signal` pass |
| M3 | Restart policy: `on-failure`, `always`, backoff, limit | `restart-on-failure`, `restart-always` pass |
| M4 | Several services at once; no torn lines | `lines-whole` passes |
| M5 | Shutdown in reverse order, the timeout, the backoff case | `start-and-stop-order`, `stubborn`, `stop-during-backoff`, `sigint`, `sigterm-reaches-service` pass |
| M6 | Reload | `reload`, `bad-reload`, `bad-start` pass |
| M7 | The design note | one page, written last |

A service goes through five states. The supervisor's whole job is to move it between them correctly, and the diagram is what you test against:

```text
                       start                          exits by itself, policy says restart
   ┌─────────┐ ───────────────────> ┌─────────┐ ──────────────────────────────> ┌─────────┐
   │ stopped │                      │ running │                                 │ backoff │
   └─────────┘ <─── it exited ───── └─────────┘ <───── the timer fires ───────── └─────────┘
        ^   after our SIGTERM          │   │ SIGTERM                       cancel on shutdown
        │                              │   v                                     │
        │                              │ ┌──────────┐  timeout: SIGKILL            │
        └──────────── exited ──────────┴─│ stopping │                              │
                                         └──────────┘ <────────────────────────────┘
   running ─ ends, policy says no, or too many restarts ─> failed (stopped, if its status was 0)
```

## 32.4 The acceptance tests

`accept.py` starts the supervisor in its own process group, in a fresh directory, with a configuration and a few small service scripts (`/bin/sh` loops that print a line and wait), and **judges the log and the processes**. It never sleeps for a guessed time: it waits, with a limit, for a log line to appear, then checks what must be true.

```text
                    ┌──────────────────────── accept.py ───────────────────────┐
  config + scripts ─┤ start supervisor ─> wait for a log line ─> send a signal ├─> judge log, /proc
                    └──────┬──────────────────────────────┬─────────────────────┘
                           v                              v
                  zig-out/bin/minisup          alt/zsup (Chapter 15's, behind a wrapper)
                  the reference                (its own file name is its prefix)
```

<!-- run: python3 accept.py --list -->
```text
$ python3 accept.py --list
17 scenarios
  start-and-stop-order   Services start in the order of the file and stop in the reverse order; the exit status is 0 and no process is left.
  output                 Standard output and error of a service become `[name] line` lines; a last line without a newline is kept.
  lines-whole            Two chatty services write 150 lines each at once: every log line is whole, and each service's lines keep their order.
  restart-on-failure     on-failure: the delay doubles (50, 100 ms) and after max_restarts the service is given up on, while others go on.
  restart-no             restart = no: one run, one report, no restart.
  restart-always         restart = always: even a clean exit (status 0) is followed by a restart.
  stop-during-backoff    SIGTERM during a backoff cancels the pending restart and the supervisor ends at once.
  killed-by-signal       A service killed by SIGKILL is reported as killed by signal 9 and restarted under on-failure; the pid is new.
  not-found              A command that does not exist: the service 'exits with status 127', as a shell does.
  stubborn               A service that ignores SIGTERM is killed after stop_timeout_ms, and the supervisor still finishes.
  reload                 SIGHUP: a new service starts, a removed one stops, a changed command restarts, an unchanged service is not touched.
  bad-reload             A configuration with an error is refused at reload and changes nothing; a good one is accepted afterwards.
  bad-start              A bad configuration at start: nothing runs and the exit status is not 0.
  no-zombies             A service that has ended is reaped: its pid does not linger as a zombie.
  stdin-and-group        A service's standard input is /dev/null, and it runs in its own process group (a Ctrl-C at the supervisor misses it).
  sigterm-reaches-service A service gets SIGTERM with its default action: the supervisor's signal mask is not inherited.
  sigint                 SIGINT stops the supervisor like SIGTERM.
```

<!-- expect: python3 accept.py --list => 17 scenarios -->

There are 17 scenarios. Run them against the reference (a few seconds), and against your own supervisor with `make accept SUP=/path/to/it`:

<!-- run: python3 accept.py -q -->
```text
$ python3 accept.py -q
17 of 17 scenarios pass
```

### Three supervisors, as in Chapter 31

1. **The reference**, `minisup`: all 17 pass.
2. **Chapter 15's `zsup`**, behind `alt/zsup` (a short shell wrapper that gives it the control socket it insists on and forwards the signals). It was written separately and earlier, and passes most of the suite; section 32.6 is about the scenario it fails.
3. **`minisup-nomask`**, the reference with one line left out (the child does not clear the signal mask it inherits). The suite must reject it:

<!-- expect: python3 accept.py --sup zig-out/bin/minisup-nomask --prefix minisup -q | tail -1 => 16 of 17 scenarios pass -->

`minisup-nomask` passes 16 of 17 scenarios: **16 of 17 scenarios pass**, and the failing one is exactly `sigterm-reaches-service`. A suite that rejected it for some other reason would be rejecting it by accident. And the suite against Chapter 15's `zsup` as shipped, for the one scenario about shutdown during a backoff: **0 of 1 scenarios pass**:

<!-- expect: python3 accept.py --sup alt/zsup --only stop-during-backoff -q | tail -1 => 0 of 1 scenarios pass -->

## 32.5 The reference implementation

`src/minisup.zig`, 496 lines, one thread, one `epoll` loop. Its design, in six decisions.

**1. Children are noticed through `SIGCHLD`.** The supervisor blocks `SIGCHLD`, `SIGTERM`, `SIGINT` and `SIGHUP` and reads them from a `signalfd` that the loop watches next to the services' output pipes. One mechanism for all children, at the price of finding out *which* service a pid belongs to; Chapter 15's `zsup` pays the other price, one `pidfd` per child. The thing to know about `SIGCHLD`: signals do not queue, so one signal can stand for several ended children and the handler must loop (Exercise 2).

```text
   three children end              signals do not queue            the loop
   ┌──────┐ ┌──────┐ ┌──────┐        ┌─────────────────┐   read signalfd: ONE SIGCHLD
   │  a   │ │  b   │ │  c   │ ─────> │ SIGCHLD pending │ ─────────────────────────────┐
   └──────┘ └──────┘ └──────┘        └─────────────────┘                              v
                                         wait4(-1, WNOHANG) ─> a, ─> b, ─> c, ─> 0 or ECHILD: stop
```

<!-- listing: src/minisup.zig:248-257 -->
```zig
fn reapChildren() void {
    while (true) {
        var st: i32 = 0;
        const rc = linux.wait4(-1, &st, linux.W.NOHANG, null);
        if (linux.errno(rc) != .SUCCESS or rc == 0) return;
        for (&services) |*s| {
            if (s.used and s.pid == @as(i32, @intCast(rc))) onExit(s, @bitCast(st));
        }
    }
}
```

**2. The child clears what it inherited.** After `fork`, the child resets the signal mask and `SIGPIPE` before `execve`: both survive an `execve`. This is the bug the `-nomask` control puts back; the documentation exercise shows its effect in `/proc`.

**3. Output is collected by the supervisor, line by line.** Each service's standard output and error are one pipe; the supervisor reads it without blocking, cuts it into lines and writes each as one `write` call, so lines never tear and no service holds the log open (which also decides the challenge, section 32.9).

<!-- listing: src/minisup.zig:59-84 -->
```zig
fn drainOutput(s: *Service) bool {
    while (true) {
        var chunk: [1024]u8 = undefined;
        const rc = linux.read(s.out, &chunk, chunk.len);
        switch (linux.errno(rc)) {
            .SUCCESS => {},
            .AGAIN => return true,
            .INTR => continue,
            else => return false,
        }
        if (rc == 0) {
            if (s.line_len > 0) emitLine(s, s.line[0..s.line_len]); // a last line without a newline
            s.line_len = 0;
            return false;
        }
        for (chunk[0..rc]) |c| {
            if (c == '\n' or s.line_len == s.line.len) {
                emitLine(s, s.line[0..s.line_len]);
                s.line_len = 0;
                if (c == '\n') continue;
            }
            s.line[s.line_len] = c;
            s.line_len += 1;
        }
    }
}
```

**4. The restart decision is one function.** `onExit` reports how the service ended, then applies the policy and the limit, and either schedules a restart (state `backoff`, a deadline) or gives up:

<!-- listing: src/minisup.zig:194-241 -->
```zig
fn onExit(s: *Service, status: u32) void {
    _ = drainOutput(s); // what it wrote before it died comes before the report of its death
    closeOutput(s);
    s.pid = 0;
    const exited = linux.W.IFEXITED(status);
    const code: u8 = if (exited) linux.W.EXITSTATUS(status) else 0;
    if (exited) {
        logLine("{s}: exited with status {d}", .{ s.spec.name, code });
    } else {
        logLine("{s}: killed by signal {d}", .{ s.spec.name, @as(u32, @intCast(@backingInt(linux.W.TERMSIG(status)))) });
    }
    const now = sys.nowMs();
    if (s.state == .stopping) { // we asked for this
        s.state = .stopped;
        s.deadline = null;
        s.failures = 0;
        logLine("{s}: stopped", .{s.spec.name});
        if (s.remove_after_stop) return release(s);
        if (s.restart_after_stop and !shutting_down) {
            s.restart_after_stop = false;
            spawn(@intCast(indexOf(s)));
        }
        return;
    }
    if (now - s.started_at >= s.spec.stable_ms) s.failures = 0; // it ran long enough to count as healthy
    const failed = !(exited and code == 0);
    const want = switch (s.spec.restart) {
        .no => false,
        .on_failure => failed,
        .always => true,
    };
    if (shutting_down or !want) {
        s.state = if (failed) .failed else .stopped;
        if (!shutting_down) logLine("{s}: not restarting (restart = {s})", .{ s.spec.name, @tagName(s.spec.restart) });
        return;
    }
    pruneRecent(s, now);
    if (s.n_recent >= s.spec.max_restarts) {
        s.state = .failed;
        logLine("{s}: giving up: {d} restarts within {d} ms", .{ s.spec.name, s.n_recent, s.spec.window_ms });
        return;
    }
    const delay = restartDelay(s);
    s.failures += 1;
    s.state = .backoff;
    s.deadline = now + delay;
    logLine("{s}: restarting in {d} ms", .{ s.spec.name, delay });
}
```

```text
   reload:  ┌ old file ┐  ┌ new file ┐      what happens
            │ a  b  c  │─>│ a  c  d  │   a: same command    -> untouched (same pid)
                                      b: gone            -> stop, then forget it
                                      c: command changed -> stop, then start again
                                      d: new             -> start
            a bad new file             -> refused, nothing changes, one log line
```

**5. Timers are the `epoll_wait` timeout.** Backoff and stop deadlines are kept in the services; `nextTimeoutMs` is the smallest, `fireTimers` runs the ones that are due. No timer threads, no `timerfd`.

**6. Shutdown looks at states, not events.** The next function is the one with the lesson in it:

<!-- listing: src/minisup.zig:318-338 -->
```zig
fn shutdownStep() bool {
    while (true) {
        var newest: ?usize = null;
        var waiting: ?usize = null;
        for (services, 0..) |s, i| {
            if (!s.used) continue;
            switch (s.state) {
                .stopping => return false, // wait for the one we asked already
                .running => newest = i,
                .backoff => waiting = i,
                .stopped, .failed => {},
            }
        }
        if (newest) |i| {
            beginStop(&services[i]);
            return false;
        }
        const i = waiting orelse return true;
        beginStop(&services[i]); // cancels the restart; the state is now .stopped
    }
}
```

Reading it against the state diagram: a `running` service is sent `SIGTERM` and the function returns, because an exit event will come; a service in `backoff` has nothing to wait for, so the function cancels it and *looks again* instead of returning. The picture of one shutdown of three services, newest first, with the second one stubborn:

```text
   time ───────────────────────────────────────────────────────────────>
   web   SIGTERM ─ exits ─┐
   app                    └ SIGTERM ───── stop_timeout ─ SIGKILL ─ killed ─┐
   db                                                                      └ SIGTERM ─ exits ─ bye
```

## 32.6 What the tests found (and what I got wrong)

- **A hang at shutdown, in the reference and in Chapter 15.** My first `shutdownStep` was `zsup`'s `shutdownDone`: find the newest service that is not stopped, ask it to stop, return "not yet" and wait for the event that its exit will cause. A service that is only *waiting for its backoff* has no process to ask: stopping it is instant, no event follows, and the loop sleeps in `epoll_wait` with no timeout for ever. `stop-during-backoff` found it in `minisup`; running the same suite on `zsup` found it there too (`zsup` as shipped: the scenario fails; the 18-line `zsup-shutdown-fix.patch` makes it pass; Chapter 15 is not changed by this project; Exercise 3). Chapter 15's own tests had not found it.
- **My first scenario for it was a coin toss.** `restart-always` stops the supervisor after the third start; whether the service is then in backoff or running is a matter of milliseconds, so the bug showed in one run and not in the next. The deterministic scenario made the state certain: a backoff of 1500 ms and a wait for the line that announces it. The coin-toss scenario stays, as a check that restarts after status 0 happen.
- **A shell hid the signal-mask bug.** My first control (`minisup-nomask`) passed all 15 scenarios of that time, because every service was a `/bin/sh` script and `dash` clears the signal mask itself when it starts. A service that is a plain program (`/bin/sleep`) does not: the scenario `sigterm-reaches-service` was added for it.
- **Not tested, and said so:** restarts under memory pressure, a service that forks children of its own (the supervisor signals only the process it started, not its group), thousands of services (the reference has 32 slots), and clock changes (timers use the monotonic clock, which the tests do not test).

## 32.7 Test plan and rubric

| Layer | What it checks | Where |
|---|---|---|
| Unit | the backoff arithmetic, the restart window | `zig build test` |
| Acceptance | the interface, scenario by scenario, on real processes | `accept.py` |
| Controls | that the suite can fail, and why | `minisup-nomask`, `alt/zsup` |

| Criterion | Points | Full marks |
|---|---|---|
| Acceptance: all 17 scenarios | 40 | 17 of 17, five runs in a row (timing flakiness counts against you) |
| No leaked processes, no zombies | 10 | the suite's own check after each scenario |
| Shutdown (order, timeout, backoff, SIGINT) | 10 | `start-and-stop-order`, `stubborn`, `stop-during-backoff`, `sigint` |
| Reload | 10 | `reload`, `bad-reload` |
| Unit tests | 10 | the arithmetic of restarts and backoff tested without a process |
| Design note | 10 | says how children are noticed, what happens when two things happen at once, one unhandled case |
| Honesty | 10 | a list of what it does not do; no claim the tests do not support |

## 32.8 Guided exercises

1. **Predict the backoff.** A service that always fails, with `backoff_ms = 30`, `backoff_max_ms = 100`, `max_restarts = 4`. Before you run it, write down every delay the log will show and the line that ends it. Then run it and explain any difference.
2. **Three at once.** Start three services and kill all three with `SIGKILL`, back to back. Does the supervisor report all three? Why does the reaping code loop?
3. **Reproduce the shutdown bug.** Show that Chapter 15's `zsup` hangs at shutdown during a backoff, apply the patch to a copy and show that it no longer does. In your own words: why did the loop wait?
4. **From a death to a log line.** With `strace`, count the `wait4` calls the supervisor makes around the death of one service and say what each returns.

## 32.9 Independent challenge: reopen the log on SIGUSR1

Log-rotation tools rename the log and then ask the daemon to open its log file again. Add that to your supervisor: on `SIGUSR1` open the log path again (append, create), switch to it, and write `SIGUSR1: log reopened` into the new file. Add a scenario to the suite that proves it (rename the log, send the signal, show that new lines go to the new file and the old one does not grow), show that the unchanged supervisor fails it, and that all 17 old scenarios still pass with your change. Then say why it is enough to reopen *one* file descriptor in this design, and what would have to change if the services wrote to the log themselves.

## 32.10 Documentation exercise

`signal(7)` says what happens to the signal mask on `fork` and on `execve`. Find the sentence. Then show its effect on a service: read `SigBlk` from `/proc/PID/status` of a `sleep` that the reference started, and of one started by `minisup-nomask`. Decode the second number into signal names.

## 32.11 Summary and what to carry forward

- A supervisor is a state machine driven by three kinds of events: a child ended, a timer is due, something to read. **Every state transition needs a way to produce the next event**, or the loop will wait for ever. That was the shutdown bug.
- Test *events in time* by waiting for lines, not by sleeping; make the state you want to test certain before you test it.
- A test that passes a broken program tells you what the test cannot see. Run the suite on controls, and ask why each fails.
- Reuse is a risk as well as a saving: the reference inherited its first bug from the code it was taught from.
- Carry forward: the pattern (a contract, a suite, controls, a patch that is verified against the suite) is the one Chapter 33 uses for a tool that reads disk images.
