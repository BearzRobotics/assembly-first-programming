//! minisup: the reference supervisor of Project 2. About 500 lines, one thread, one epoll loop; no control socket, no
//! daemon mode: everything is controlled by signals and observed in the log (the interface of README section 32.2).
//!
//!     minisup [--log PATH] CONFIG        SIGHUP reloads CONFIG; SIGTERM or SIGINT stops everything, newest service first
//!
//! The configuration format and its parser are Chapter 15's. Unlike Chapter 15's zsup, children are noticed through SIGCHLD
//! and `wait4(-1, WNOHANG)` instead of one pidfd each: one mechanism for all children, at the price of having to find out which
//! service a pid belongs to.
const std = @import("std");
const sys = @import("sys");
const config = @import("config");
const linux = sys.linux;
const bugs = @import("bugs"); // build options that put a classic bug back, for the control of `make test` (see build.zig)

const max_services = 32;
const State = enum { stopped, running, stopping, backoff, failed };

const Service = struct {
    used: bool = false,
    spec: config.Spec = undefined,
    state: State = .stopped,
    pid: i32 = 0,
    out: i32 = -1, // the read end of the pipe the service's standard output and error go into
    deadline: ?u64 = null, // backoff: restart then; stopping: SIGKILL then
    started_at: u64 = 0,
    failures: u32 = 0, // consecutive failures: the exponent of the backoff
    recent: [64]u64 = undefined, // when the recent restarts happened (for max_restarts within window_ms)
    n_recent: usize = 0,
    line: [1024]u8 = undefined, // the output line being collected
    line_len: usize = 0,
    restart_after_stop: bool = false, // reload changed its command: start it again when it has stopped
    remove_after_stop: bool = false, // reload removed it
};

var services: [max_services]Service = @splat(.{});
var arena: std.mem.Allocator = undefined;
var envp: [*:null]const ?[*:0]const u8 = undefined;
var epfd: i32 = -1;
var log_fd: i32 = 1;
var config_path: [:0]const u8 = undefined;
var shutting_down = false;

// ---- the log ------------------------------------------------------------------------------------------------------

/// One write(2) per line, so lines are never torn, whatever else shares the file.
fn logLine(comptime fmt: []const u8, args: anytype) void {
    var buf: [512]u8 = undefined;
    const text = std.fmt.bufPrint(&buf, "minisup: " ++ fmt ++ "\n", args) catch return;
    sys.writeAll(log_fd, text);
}

fn emitLine(s: *Service, text: []const u8) void {
    var buf: [1100]u8 = undefined;
    const out = std.fmt.bufPrint(&buf, "[{s}] {s}\n", .{ s.spec.name, text }) catch return;
    sys.writeAll(log_fd, out);
}

/// Read what the service wrote, split it into lines. Returns false at end of file.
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

fn closeOutput(s: *Service) void {
    if (s.out < 0) return;
    _ = linux.epoll_ctl(epfd, linux.EPOLL.CTL_DEL, s.out, null);
    sys.close(s.out);
    s.out = -1;
}

// ---- starting -----------------------------------------------------------------------------------------------------

fn findExe(name: []const u8, buf: *[512:0]u8) ?[*:0]const u8 {
    if (std.mem.indexOfScalar(u8, name, '/') != null) {
        const p = std.fmt.bufPrintSentinel(buf, "{s}", .{name}, 0) catch return null;
        return p.ptr;
    }
    var dirs = std.mem.splitScalar(u8, "/usr/local/bin:/usr/bin:/bin", ':');
    while (dirs.next()) |dir| {
        const p = std.fmt.bufPrintSentinel(buf, "{s}/{s}", .{ dir, name }, 0) catch continue;
        if (linux.errno(linux.access(p.ptr, linux.X_OK)) == .SUCCESS) return p.ptr;
    }
    return null;
}

fn spawn(idx: usize) void {
    const s = &services[idx];
    const fds = sys.pipe() catch {
        logLine("{s}: cannot create a pipe", .{s.spec.name});
        s.state = .failed;
        return;
    };
    const pid = sys.fork() catch {
        logLine("{s}: fork failed", .{s.spec.name});
        sys.close(fds[0]);
        sys.close(fds[1]);
        s.state = .failed;
        return;
    };
    if (pid == 0) {
        // The child: only system calls from here to execve. Its own process group (a Ctrl-C at the supervisor does not
        // reach it), and an empty signal mask: the mask survives fork AND execve, and ours blocks SIGTERM.
        _ = linux.setpgid(0, 0);
        const empty = linux.sigemptyset();
        if (!bugs.keep_signal_mask) _ = linux.sigprocmask(linux.SIG.SETMASK, &empty, null);
        const dflt: linux.Sigaction = .{ .handler = .{ .handler = linux.SIG.DFL }, .mask = linux.sigemptyset(), .flags = 0 };
        _ = linux.sigaction(.PIPE, &dflt, null);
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
        if (argv[0]) |a| {
            if (findExe(std.mem.span(a), &path)) |e| _ = linux.execve(e, @ptrCast(&argv), envp);
        }
        sys.eprint("minisup: cannot execute '{s}'\n", .{s.spec.command});
        sys.exit(127);
    }
    sys.close(fds[1]);
    const fl = linux.fcntl(fds[0], linux.F.GETFL, 0); // the read end must not block: one quiet service must not freeze the loop
    _ = linux.fcntl(fds[0], linux.F.SETFL, fl | @as(usize, @as(u32, @bitCast(linux.O{ .NONBLOCK = true }))));
    s.out = fds[0];
    s.pid = pid;
    s.state = .running;
    s.started_at = sys.nowMs();
    s.deadline = null;
    s.line_len = 0;
    var ev: linux.epoll_event = .{ .events = linux.EPOLL.IN, .data = .{ .u64 = idx } };
    _ = linux.epoll_ctl(epfd, linux.EPOLL.CTL_ADD, s.out, &ev);
    logLine("{s}: started", .{s.spec.name});
}

// ---- when a service ends ------------------------------------------------------------------------------------------

fn restartDelay(s: *const Service) u64 {
    var d: u64 = s.spec.backoff_ms;
    var i: u32 = 0;
    while (i < s.failures and d < s.spec.backoff_max_ms) : (i += 1) d *|= 2;
    return @min(d, s.spec.backoff_max_ms);
}

fn pruneRecent(s: *Service, now: u64) void {
    var keep: usize = 0;
    for (s.recent[0..s.n_recent]) |t| {
        if (now - t <= s.spec.window_ms) {
            s.recent[keep] = t;
            keep += 1;
        }
    }
    s.n_recent = keep;
}

fn release(s: *Service) void {
    s.used = false;
    s.state = .stopped;
}

/// A child with this pid ended with this raw wait status.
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

fn indexOf(s: *Service) usize {
    return (@intFromPtr(s) - @intFromPtr(&services[0])) / @sizeOf(Service);
}

/// SIGCHLD: collect every child that has ended (one signal can stand for several).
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

// ---- stopping -----------------------------------------------------------------------------------------------------

fn beginStop(s: *Service) void {
    switch (s.state) {
        .running => {
            _ = linux.kill(s.pid, .TERM);
            s.state = .stopping;
            s.deadline = sys.nowMs() + s.spec.stop_timeout_ms;
            logLine("{s}: stopping (SIGTERM)", .{s.spec.name});
        },
        .backoff => { // not running: cancel the pending restart
            s.state = .stopped;
            s.deadline = null;
            logLine("{s}: stopped", .{s.spec.name});
            if (s.remove_after_stop) release(s);
        },
        else => if (s.remove_after_stop and s.state != .stopping) release(s),
    }
}

fn fireTimers() void {
    const now = sys.nowMs();
    for (&services, 0..) |*s, idx| {
        if (!s.used) continue;
        const d = s.deadline orelse continue;
        if (d > now) continue;
        s.deadline = null;
        switch (s.state) {
            .backoff => {
                if (s.n_recent < s.recent.len) {
                    s.recent[s.n_recent] = now;
                    s.n_recent += 1;
                }
                spawn(idx);
            },
            .stopping => {
                logLine("{s}: did not stop within {d} ms: SIGKILL", .{ s.spec.name, s.spec.stop_timeout_ms });
                _ = linux.kill(s.pid, .KILL);
            },
            else => {},
        }
    }
}

fn nextTimeoutMs() i32 {
    const now = sys.nowMs();
    var best: ?u64 = null;
    for (services) |s| {
        if (!s.used) continue;
        if (s.deadline) |d| if (best == null or d < best.?) {
            best = d;
        };
    }
    const b = best orelse return -1;
    return if (b <= now) 0 else @intCast(@min(b - now, 60_000));
}

/// Shutdown stops one service at a time, the newest first. True when nothing is left. A service that is only waiting to be
/// restarted has nothing to stop: its restart is cancelled at once, which must not leave the loop waiting for an event.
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

// ---- the configuration --------------------------------------------------------------------------------------------

fn readFile(path: [:0]const u8) ![]u8 {
    const fd: i32 = @intCast(try sys.check(linux.open(path.ptr, .{ .ACCMODE = .RDONLY, .CLOEXEC = true }, 0)));
    defer sys.close(fd);
    var list: std.ArrayList(u8) = .empty;
    var chunk: [4096]u8 = undefined;
    while (true) {
        const n = try sys.read(fd, &chunk);
        if (n == 0) break;
        try list.appendSlice(arena, chunk[0..n]);
    }
    return list.items;
}

/// Read the file and make the running services match it. A bad file changes nothing. Returns false if it was bad.
fn loadConfig(initial: bool) bool {
    const text = readFile(config_path) catch {
        logLine("cannot read {s}", .{config_path});
        return false;
    };
    const result = config.parse(arena, text) catch {
        logLine("out of memory", .{});
        return false;
    };
    const specs = switch (result) {
        .ok => |s| s,
        .err => |e| {
            logLine("configuration error: line {d}: {s}{s}", .{ e.line, e.what, if (initial) "" else " (the old configuration stays)" });
            return false;
        },
    };
    // services that are gone from the file
    for (&services) |*s| {
        if (!s.used) continue;
        const kept = for (specs) |n| {
            if (std.mem.eql(u8, n.name, s.spec.name)) break true;
        } else false;
        if (!kept) {
            s.remove_after_stop = true;
            beginStop(s);
        }
    }
    // services that are new, or that changed
    for (specs) |n| {
        const found: ?*Service = for (&services) |*s| {
            if (s.used and !s.remove_after_stop and std.mem.eql(u8, s.spec.name, n.name)) break s;
        } else null;
        if (found) |s| {
            const changed = s.spec.needsRestart(n);
            s.spec = n;
            if (changed) switch (s.state) {
                .running => {
                    s.restart_after_stop = true;
                    beginStop(s);
                },
                .backoff, .failed, .stopped => {
                    s.failures = 0;
                    s.n_recent = 0;
                    s.deadline = null;
                    spawn(indexOf(s));
                },
                .stopping => s.restart_after_stop = true,
            };
        } else {
            const slot = for (&services, 0..) |*s, i| {
                if (!s.used) break i;
            } else {
                logLine("{s}: too many services", .{n.name});
                continue;
            };
            services[slot] = .{ .used = true, .spec = n };
            spawn(slot);
        }
    }
    return true;
}

pub fn main(init: std.process.Init) !void {
    arena = init.arena.allocator();
    envp = init.minimal.environ.block.slice.ptr;
    var cfg: ?[:0]const u8 = null;
    var it = init.minimal.args.iterate();
    _ = it.next();
    while (it.next()) |a| {
        if (std.mem.eql(u8, a, "--log")) {
            const p = it.next() orelse usage();
            log_fd = @intCast(try sys.check(linux.open(p.ptr, .{ .ACCMODE = .WRONLY, .CREAT = true, .APPEND = true, .CLOEXEC = true }, 0o600)));
        } else if (a.len > 0 and a[0] == '-') usage() else cfg = a;
    }
    config_path = cfg orelse usage();

    // signals: blocked, and read from a file descriptor; SIGPIPE ignored
    var set = linux.sigemptyset();
    for ([_]linux.SIG{ .CHLD, .TERM, .INT, .HUP }) |s| linux.sigaddset(&set, s);
    _ = linux.sigprocmask(linux.SIG.BLOCK, &set, null);
    const ign: linux.Sigaction = .{ .handler = .{ .handler = linux.SIG.IGN }, .mask = linux.sigemptyset(), .flags = 0 };
    _ = linux.sigaction(.PIPE, &ign, null);
    const sfd: i32 = @intCast(try sys.check(linux.signalfd(-1, &set, linux.SFD.CLOEXEC | linux.SFD.NONBLOCK)));
    epfd = @intCast(try sys.check(linux.epoll_create1(linux.EPOLL.CLOEXEC)));
    var ev: linux.epoll_event = .{ .events = linux.EPOLL.IN, .data = .{ .u64 = std.math.maxInt(u64) } };
    _ = try sys.check(linux.epoll_ctl(epfd, linux.EPOLL.CTL_ADD, sfd, &ev));

    if (!loadConfig(true)) sys.exit(1);

    var events: [32]linux.epoll_event = undefined;
    while (true) {
        if (shutting_down and shutdownStep()) break;
        const n = sys.check(linux.epoll_wait(epfd, &events, events.len, nextTimeoutMs())) catch 0;
        for (events[0..n]) |e| {
            if (e.data.u64 == std.math.maxInt(u64)) {
                var si: linux.signalfd_siginfo = undefined;
                while (linux.errno(linux.read(sfd, @ptrCast(&si), @sizeOf(linux.signalfd_siginfo))) == .SUCCESS) {
                    const signo: u32 = si.signo;
                    if (signo == @as(u32, @intCast(@backingInt(linux.SIG.CHLD)))) {
                        reapChildren();
                    } else if (signo == @as(u32, @intCast(@backingInt(linux.SIG.HUP)))) {
                        logLine("SIGHUP: reloading", .{});
                        _ = loadConfig(false);
                    } else {
                        logLine("signal {d}: shutting down", .{signo});
                        shutting_down = true;
                    }
                }
            } else {
                const s = &services[@intCast(e.data.u64)];
                if (s.used and s.out >= 0 and !drainOutput(s)) closeOutput(s);
            }
        }
        fireTimers();
    }
    logLine("all services stopped, bye", .{});
}

fn usage() noreturn {
    sys.eprint("usage: minisup [--log PATH] CONFIG\n", .{});
    sys.exit(2);
}

test "the restart delay doubles with each consecutive failure and stops at the cap" {
    var s: Service = .{ .spec = .{ .name = "x", .command = "y", .backoff_ms = 100, .backoff_max_ms = 1000 } };
    const want = [_]u64{ 100, 200, 400, 800, 1000, 1000 };
    for (want) |w| {
        try std.testing.expectEqual(w, restartDelay(&s));
        s.failures += 1;
    }
}

test "only restarts inside the window count" {
    var s: Service = .{ .spec = .{ .name = "x", .command = "y", .window_ms = 1000 } };
    s.recent[0] = 100;
    s.recent[1] = 900;
    s.n_recent = 2;
    pruneRecent(&s, 1500); // 100 is 1400 ms old: out; 900 is 600 ms old: in
    try std.testing.expectEqual(@as(usize, 1), s.n_recent);
    try std.testing.expectEqual(@as(u64, 900), s.recent[0]);
}
