//! zsup: a small process supervisor. An educational component, not a replacement for systemd, OpenRC or runit.
//!
//!   zsup [--daemon] [--pidfile PATH] [--log PATH] [--timestamps] [--verbose] --socket PATH CONFIG
//!
//! It starts the services of CONFIG (see config.zig) in file order, captures their output line by line into one log,
//! restarts them by policy with exponential backoff, answers commands on a UNIX socket (`zsupctl`), reloads its
//! configuration on SIGHUP or `reload`, and on SIGTERM / SIGINT / `shutdown` stops the services in reverse order.
//!
//! One thread, one epoll loop watching: a signalfd (SIGTERM, SIGINT, SIGHUP), the control socket and its clients, each
//! service's output pipe, and each service's pidfd (readable when the process has exited).
const std = @import("std");
const sys = @import("sys.zig");
const config = @import("config.zig");
const linux = sys.linux;

const max_services = 16;
const max_clients = 8;

pub const State = enum { stopped, running, stopping, backoff, failed };

const Service = struct {
    used: bool = false,
    seq: u64 = 0, // start order: services are stopped in reverse order of seq
    spec: config.Spec = undefined,
    state: State = .stopped,
    pid: i32 = 0,
    pidfd: i32 = -1, // readable when the process has exited; also an unforgeable handle for signals
    logfd: i32 = -1, // the read end of the pipe the service's stdout and stderr go into
    line: [512]u8 = undefined,
    line_len: usize = 0,
    started_at: u64 = 0,
    deadline: ?u64 = null, // backoff: restart then; stopping: send SIGKILL then
    failures: u32 = 0, // consecutive failures (the backoff exponent)
    restarts: u32 = 0, // restarts so far, in all
    recent: [32]u64 = undefined, // times of the latest restarts, for "at most N within the window"
    n_recent: usize = 0,
    last: [24]u8 = undefined, // how the last run ended
    last_len: usize = 0,
    restart_after_stop: bool = false,
    remove_after_stop: bool = false,
};

const Client = struct { fd: i32 = -1, buf: [256]u8 = undefined, len: usize = 0 };

const Kind = enum(u32) { signal, listener, client, log, pidfd };

fn tag(kind: Kind, idx: usize) u64 {
    return (@as(u64, @intFromEnum(kind)) << 32) | idx;
}

// ---- global state (one supervisor per process) -------------------------------------------------------------------

var services: [max_services]Service = @splat(.{});
var clients: [max_clients]Client = @splat(.{});
var next_seq: u64 = 1;
var epfd: i32 = -1;
var log_fd: i32 = 1;
var timestamps = false;
var verbose = false;
var started_ms: u64 = 0;
var shutting_down = false;
var config_path: []const u8 = "";
var arena: std.mem.Allocator = undefined;
var envp: [*:null]const ?[*:0]const u8 = undefined;

// ---- logging -------------------------------------------------------------------------------------------------------

fn logLine(comptime fmt: []const u8, args: anytype) void {
    var buf: [1024]u8 = undefined;
    var n: usize = 0;
    if (timestamps) n = (std.fmt.bufPrint(&buf, "[{d:>7}ms] ", .{sys.nowMs() - started_ms}) catch return).len;
    n += (std.fmt.bufPrint(buf[n..], fmt ++ "\n", args) catch return).len;
    sys.writeAll(log_fd, buf[0..n]);
}

fn nameOf(s: *const Service) []const u8 {
    return s.spec.name;
}

fn setLast(s: *Service, comptime fmt: []const u8, args: anytype) void {
    const out = std.fmt.bufPrint(&s.last, fmt, args) catch s.last[0..0];
    s.last_len = out.len;
}

// ---- starting a service ------------------------------------------------------------------------------------------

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

// ---- the service's output ----------------------------------------------------------------------------------------

fn emitLine(s: *Service, text: []const u8) void {
    var buf: [640]u8 = undefined;
    var n: usize = 0;
    if (timestamps) n = (std.fmt.bufPrint(&buf, "[{d:>7}ms] ", .{sys.nowMs() - started_ms}) catch return).len;
    n += (std.fmt.bufPrint(buf[n..], "[{s}] {s}\n", .{ nameOf(s), text }) catch return).len;
    sys.writeAll(log_fd, buf[0..n]);
}

/// Read what the service has written; split it into lines. Returns false at end of file.
fn drainOutput(s: *Service) bool {
    while (true) {
        var chunk: [1024]u8 = undefined;
        const rc = linux.read(s.logfd, &chunk, chunk.len);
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

fn closeOutput(idx: usize) void {
    const s = &services[idx];
    if (s.logfd < 0) return;
    _ = linux.epoll_ctl(epfd, linux.EPOLL.CTL_DEL, s.logfd, null);
    sys.close(s.logfd);
    s.logfd = -1;
}

// ---- when a service ends -----------------------------------------------------------------------------------------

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

fn restartDelay(s: *const Service) u64 {
    var d: u64 = s.spec.backoff_ms;
    var i: u32 = 0;
    while (i < s.failures and d < s.spec.backoff_max_ms) : (i += 1) d *|= 2;
    return @min(d, s.spec.backoff_max_ms);
}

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

fn release(idx: usize) void {
    services[idx].used = false;
    services[idx].state = .stopped;
}

// ---- stopping a service ------------------------------------------------------------------------------------------

fn beginStop(idx: usize) void {
    const s = &services[idx];
    switch (s.state) {
        .running => {
            _ = linux.pidfd_send_signal(s.pidfd, .TERM, null, 0); // by pidfd: it cannot hit a process that reused the pid
            s.state = .stopping;
            s.deadline = sys.nowMs() + s.spec.stop_timeout_ms;
            logLine("zsup: {s}: stopping (SIGTERM)", .{nameOf(s)});
        },
        .backoff => { // not running: cancel the pending restart
            s.state = .stopped;
            s.deadline = null;
            logLine("zsup: {s}: stopped", .{nameOf(s)});
            if (s.remove_after_stop) release(idx);
        },
        else => if (s.remove_after_stop and s.state != .stopping) release(idx),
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
                s.restarts += 1;
                spawn(idx);
            },
            .stopping => {
                logLine("zsup: {s}: did not stop within {d} ms: SIGKILL", .{ nameOf(s), s.spec.stop_timeout_ms });
                _ = linux.pidfd_send_signal(s.pidfd, .KILL, null, 0);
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

/// Shutdown stops the services one at a time, newest first, and is finished when none is running.
fn shutdownDone() bool {
    var newest: ?usize = null;
    for (services, 0..) |s, i| {
        if (!s.used or s.state == .stopped or s.state == .failed) continue;
        if (newest == null or s.seq > services[newest.?].seq) newest = i;
    }
    const i = newest orelse return true;
    if (services[i].state != .stopping) beginStop(i);
    return false;
}

// ---- configuration -----------------------------------------------------------------------------------------------

fn readFile(path: []const u8, a: std.mem.Allocator) ![]u8 {
    var pz: [512:0]u8 = undefined;
    const p = try std.fmt.bufPrintSentinel(&pz, "{s}", .{path}, 0);
    const fd: i32 = @intCast(try sys.check(linux.open(p.ptr, .{ .ACCMODE = .RDONLY, .CLOEXEC = true }, 0)));
    defer sys.close(fd);
    var out: std.ArrayList(u8) = .empty;
    var buf: [4096]u8 = undefined;
    while (true) {
        const n = try sys.read(fd, &buf);
        if (n == 0) break;
        try out.appendSlice(a, buf[0..n]);
    }
    return out.items;
}

fn findService(name: []const u8) ?usize {
    for (services, 0..) |s, i| if (s.used and std.mem.eql(u8, s.spec.name, name)) return i;
    return null;
}

fn addService(spec: config.Spec) bool {
    for (&services) |*s| {
        if (s.used) continue;
        s.* = .{ .used = true, .seq = next_seq, .spec = spec };
        next_seq += 1;
        return true;
    }
    return false;
}

fn applyConfig(specs: []const config.Spec, first_time: bool) void {
    // services the new file no longer mentions are stopped and dropped
    for (&services, 0..) |*s, i| {
        if (!s.used) continue;
        const found = for (specs) |sp| {
            if (std.mem.eql(u8, sp.name, s.spec.name)) break true;
        } else false;
        if (!found) {
            logLine("zsup: {s}: removed from the configuration", .{nameOf(s)});
            s.remove_after_stop = true;
            if (s.state == .stopping) continue;
            beginStop(i);
            if (s.used and (s.state == .stopped or s.state == .failed)) release(i);
        }
    }
    for (specs) |sp| {
        if (findService(sp.name)) |i| {
            const s = &services[i];
            const changed = s.spec.needsRestart(sp);
            s.spec = sp;
            if (changed and !first_time and s.state == .running) {
                logLine("zsup: {s}: command changed, restarting", .{sp.name});
                s.restart_after_stop = true;
                beginStop(i);
            }
        } else {
            if (!addService(sp)) {
                logLine("zsup: {s}: too many services (limit {d})", .{ sp.name, max_services });
                continue;
            }
            const added = findService(sp.name).?;
            spawn(added);
        }
    }
}

fn loadConfig(first_time: bool) bool {
    const text = readFile(config_path, arena) catch |e| {
        logLine("zsup: cannot read {s}: {s}", .{ config_path, @errorName(e) });
        return false;
    };
    const r = config.parse(arena, text) catch {
        logLine("zsup: out of memory while reading the configuration", .{});
        return false;
    };
    switch (r) {
        .err => |e| {
            logLine("zsup: {s}: line {d}: {s}", .{ config_path, e.line, e.what });
            return false;
        },
        .ok => |specs| {
            applyConfig(specs, first_time);
            return true;
        },
    }
}

// ---- the control socket --------------------------------------------------------------------------------------------

const Reply = struct {
    buf: [2048]u8 = undefined,
    len: usize = 0,
    fn add(r: *Reply, comptime fmt: []const u8, args: anytype) void {
        const out = std.fmt.bufPrint(r.buf[r.len..], fmt, args) catch return;
        r.len += out.len;
    }
};

fn handleCommand(line: []const u8, r: *Reply) void {
    var words = std.mem.tokenizeScalar(u8, line, ' ');
    const cmd = words.next() orelse return r.add("error: empty command\n", .{});
    if (std.mem.eql(u8, cmd, "status")) {
        const v = if (words.next()) |a| std.mem.eql(u8, a, "-v") else false;
        var order: [max_services]usize = undefined;
        var n: usize = 0;
        for (services, 0..) |s, i| if (s.used) {
            order[n] = i;
            n += 1;
        };
        std.mem.sort(usize, order[0..n], {}, struct {
            fn lt(_: void, a: usize, b: usize) bool {
                return services[a].seq < services[b].seq;
            }
        }.lt);
        for (order[0..n]) |i| {
            const s = &services[i];
            r.add("{s:<10} {s:<8} restarts={d} last={s}", .{ s.spec.name, @tagName(s.state), s.restarts, if (s.last_len == 0) "-" else s.last[0..s.last_len] });
            if (v) r.add(" pid={d}", .{s.pid});
            r.add("\n", .{});
        }
        return;
    }
    if (std.mem.eql(u8, cmd, "shutdown")) {
        shutting_down = true;
        return r.add("ok: shutting down\n", .{});
    }
    if (std.mem.eql(u8, cmd, "reload")) {
        return if (loadConfig(false)) r.add("ok: reloaded\n", .{}) else r.add("error: reload failed (see the log); the old configuration stays\n", .{});
    }
    const is_start = std.mem.eql(u8, cmd, "start");
    const is_stop = std.mem.eql(u8, cmd, "stop");
    const is_restart = std.mem.eql(u8, cmd, "restart");
    if (is_start or is_stop or is_restart) {
        if (shutting_down) return r.add("error: shutting down\n", .{});
        const name = words.next() orelse return r.add("error: {s} needs a service name\n", .{cmd});
        const i = findService(name) orelse return r.add("error: no such service: {s}\n", .{name});
        const s = &services[i];
        if (is_stop) {
            s.restart_after_stop = false;
            beginStop(i);
            return r.add("ok: stopping {s}\n", .{name});
        }
        if (is_restart and (s.state == .running or s.state == .backoff)) {
            if (s.state == .backoff) {
                s.state = .stopped;
                s.deadline = null;
                spawn(i);
            } else {
                s.restart_after_stop = true;
                beginStop(i);
            }
            return r.add("ok: restarting {s}\n", .{name});
        }
        if (s.state == .running or s.state == .stopping or s.state == .backoff) return r.add("error: {s} is already {s}\n", .{ name, @tagName(s.state) });
        s.failures = 0; // a start by hand clears the history
        s.n_recent = 0;
        spawn(i);
        return r.add("ok: starting {s}\n", .{name});
    }
    r.add("error: unknown command '{s}'\n", .{cmd});
}

const Ucred = extern struct { pid: i32, uid: u32, gid: u32 };

fn serveClient(idx: usize) void {
    const c = &clients[idx];
    const rc = linux.read(c.fd, c.buf[c.len..].ptr, c.buf.len - c.len);
    if (linux.errno(rc) != .SUCCESS or rc == 0) return dropClient(idx);
    c.len += rc;
    const nl = std.mem.indexOfScalar(u8, c.buf[0..c.len], '\n') orelse {
        if (c.len == c.buf.len) dropClient(idx); // a line that never ends
        return;
    };
    var r: Reply = .{};
    // who is calling? the kernel says (Chapter 14): only the same user may command the supervisor
    var cred: Ucred = undefined;
    var clen: linux.socklen_t = @sizeOf(Ucred);
    const ok = linux.errno(linux.getsockopt(c.fd, linux.SOL.SOCKET, linux.SO.PEERCRED, std.mem.asBytes(&cred), &clen)) == .SUCCESS and cred.uid == linux.getuid();
    if (ok) handleCommand(std.mem.trim(u8, c.buf[0..nl], " \r"), &r) else r.add("error: permission denied\n", .{});
    _ = linux.sendto(c.fd, &r.buf, r.len, linux.MSG.NOSIGNAL, null, 0);
    dropClient(idx);
}

fn dropClient(idx: usize) void {
    const c = &clients[idx];
    _ = linux.epoll_ctl(epfd, linux.EPOLL.CTL_DEL, c.fd, null);
    sys.close(c.fd);
    c.* = .{};
}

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

// ---- becoming a daemon ---------------------------------------------------------------------------------------------

/// The classic recipe: fork and let the parent exit (we are no longer a process-group leader, the shell can finish);
/// setsid (a new session, no controlling terminal); fork again and let that parent exit (the daemon is not a session leader,
/// so it can never acquire a terminal); chdir to / (do not keep a directory busy); umask; standard streams to /dev/null or a log.
fn daemonize() !void {
    if (try sys.fork() != 0) sys.exit(0);
    _ = try sys.check(linux.setsid());
    if (try sys.fork() != 0) sys.exit(0);
    _ = linux.chdir("/");
    const fd: i32 = @intCast(try sys.check(linux.open("/dev/null", .{ .ACCMODE = .RDWR }, 0)));
    _ = linux.dup2(fd, 0);
    if (log_fd == 1) _ = linux.dup2(fd, 1);
    _ = linux.dup2(if (log_fd == 1) fd else log_fd, 2);
}

fn usage() noreturn {
    sys.eprint("usage: zsup [--daemon] [--pidfile PATH] [--log PATH] [--timestamps] [--verbose] --socket PATH CONFIG\n", .{});
    sys.exit(2);
}

pub fn main(init: std.process.Init) !void {
    arena = init.arena.allocator();
    envp = init.minimal.environ.block.slice.ptr;
    var daemon = false;
    var pidfile: ?[:0]const u8 = null;
    var logpath: ?[:0]const u8 = null;
    var sockpath: ?[:0]const u8 = null;
    var cfg: ?[:0]const u8 = null;
    var it = init.minimal.args.iterate();
    _ = it.next();
    while (it.next()) |a| {
        if (std.mem.eql(u8, a, "--daemon")) daemon = true else if (std.mem.eql(u8, a, "--timestamps")) timestamps = true else if (std.mem.eql(u8, a, "--verbose")) verbose = true else if (std.mem.eql(u8, a, "--pidfile")) pidfile = it.next() orelse usage() else if (std.mem.eql(u8, a, "--log")) logpath = it.next() orelse usage() else if (std.mem.eql(u8, a, "--socket")) sockpath = it.next() orelse usage() else if (a.len > 0 and a[0] == '-') usage() else cfg = a;
    }
    const sock = sockpath orelse usage();
    config_path = cfg orelse usage();
    if (daemon and (config_path[0] != '/' or sock[0] != '/')) {
        sys.eprint("zsup: --daemon changes the directory to /: the configuration and socket paths must be absolute\n", .{});
        sys.exit(2);
    }
    if (logpath) |p| log_fd = @intCast(try sys.check(linux.open(p.ptr, .{ .ACCMODE = .WRONLY, .CREAT = true, .APPEND = true, .CLOEXEC = true }, 0o600)));
    started_ms = sys.nowMs();

    // everything that can fail at start-up fails BEFORE we daemonize, while there is still a terminal to say why
    const lfd = bindControl(sock) catch |e| {
        sys.eprint("zsup: cannot use the control socket {s}: {s}{s}\n", .{ sock, @errorName(e), if (e == error.AddressInUse) " (another zsup is running)" else "" });
        sys.exit(1);
    };
    if (daemon) try daemonize();
    if (pidfile) |p| {
        var buf: [32]u8 = undefined;
        const txt = std.fmt.bufPrint(&buf, "{d}\n", .{sys.getpid()}) catch unreachable;
        const fd: i32 = @intCast(try sys.check(linux.open(p.ptr, .{ .ACCMODE = .WRONLY, .CREAT = true, .TRUNC = true, .CLOEXEC = true }, 0o644)));
        _ = try sys.write(fd, txt);
        sys.close(fd);
    }

    // signals: block them and read them from a file descriptor; ignore SIGPIPE (a client that vanishes must not kill us)
    var set = linux.sigemptyset();
    for ([_]linux.SIG{ .TERM, .INT, .HUP }) |s| linux.sigaddset(&set, s);
    _ = linux.sigprocmask(linux.SIG.BLOCK, &set, null);
    const ign: linux.Sigaction = .{ .handler = .{ .handler = linux.SIG.IGN }, .mask = linux.sigemptyset(), .flags = 0 };
    _ = linux.sigaction(.PIPE, &ign, null);
    const sfd: i32 = @intCast(try sys.check(linux.signalfd(-1, &set, linux.SFD.CLOEXEC | linux.SFD.NONBLOCK)));

    epfd = @intCast(try sys.check(linux.epoll_create1(linux.EPOLL.CLOEXEC)));
    var ev: linux.epoll_event = .{ .events = linux.EPOLL.IN, .data = .{ .u64 = tag(.signal, 0) } };
    _ = try sys.check(linux.epoll_ctl(epfd, linux.EPOLL.CTL_ADD, sfd, &ev));
    ev.data.u64 = tag(.listener, 0);
    _ = try sys.check(linux.epoll_ctl(epfd, linux.EPOLL.CTL_ADD, lfd, &ev));

    logLine("zsup: starting", .{});
    if (!loadConfig(true)) {
        _ = linux.unlink(sock.ptr);
        sys.exit(1);
    }

    var events: [32]linux.epoll_event = undefined;
    while (true) {
        if (shutting_down and shutdownDone()) break;
        const n = sys.check(linux.epoll_wait(epfd, &events, events.len, nextTimeoutMs())) catch 0;
        for (events[0..n]) |e| {
            const kind: Kind = @enumFromInt(@as(u32, @intCast(e.data.u64 >> 32)));
            const idx: usize = @intCast(e.data.u64 & 0xffff_ffff);
            switch (kind) {
                .signal => {
                    var si: linux.signalfd_siginfo = undefined;
                    while (linux.errno(linux.read(sfd, @ptrCast(&si), @sizeOf(linux.signalfd_siginfo))) == .SUCCESS) {
                        if (si.signo == @backingInt(linux.SIG.HUP)) {
                            logLine("zsup: SIGHUP: reloading", .{});
                            _ = loadConfig(false);
                        } else {
                            logLine("zsup: signal {d}: shutting down", .{si.signo});
                            shutting_down = true;
                        }
                    }
                },
                .listener => {
                    while (true) {
                        const fd = linux.accept4(lfd, null, null, linux.SOCK.NONBLOCK | linux.SOCK.CLOEXEC);
                        if (linux.errno(fd) != .SUCCESS) break;
                        const slot = for (&clients, 0..) |*c, i| {
                            if (c.fd < 0) break i;
                        } else {
                            sys.close(@intCast(fd));
                            continue;
                        };
                        clients[slot].fd = @intCast(fd);
                        var cev: linux.epoll_event = .{ .events = linux.EPOLL.IN, .data = .{ .u64 = tag(.client, slot) } };
                        _ = linux.epoll_ctl(epfd, linux.EPOLL.CTL_ADD, @intCast(fd), &cev);
                    }
                },
                .client => if (clients[idx].fd >= 0) serveClient(idx),
                .log => if (services[idx].used and services[idx].logfd >= 0) {
                    if (!drainOutput(&services[idx])) closeOutput(idx);
                },
                .pidfd => if (services[idx].used and services[idx].pidfd >= 0) onExit(idx),
            }
        }
        fireTimers();
    }
    logLine("zsup: all services stopped, bye", .{});
    _ = linux.unlink(sock.ptr);
    if (pidfile) |p| _ = linux.unlink(p.ptr);
}

test "the restart delay doubles with each consecutive failure and stops at the cap" {
    var s: Service = .{ .spec = .{ .name = "x", .command = "y", .backoff_ms = 100, .backoff_max_ms = 1000 } };
    const want = [_]u64{ 100, 200, 400, 800, 1000, 1000 };
    for (want) |w| {
        try std.testing.expectEqual(w, restartDelay(&s));
        s.failures += 1;
    }
}

test "event tags keep the kind and the index apart" {
    const t = tag(.pidfd, 7);
    try std.testing.expectEqual(@as(u64, 7), t & 0xffff_ffff);
    try std.testing.expectEqual(@as(u32, @intFromEnum(Kind.pidfd)), @as(u32, @intCast(t >> 32)));
}

test {
    _ = @import("config.zig");
}
