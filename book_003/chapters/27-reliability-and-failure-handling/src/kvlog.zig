//! kvlog: a durable key-value store in one file (a write-ahead log), and the tools around it.
//!
//!   kvlog put FILE KEY VALUE [OPTIONS]     kvlog get FILE KEY     kvlog del FILE KEY [OPTIONS]
//!   kvlog dump FILE                        kvlog recover FILE     (the recovery report)
//!   kvlog serve FILE [OPTIONS]             commands on standard input, one per line; SIGTERM or EOF flushes and exits
//!   kvlog watch TIMEOUT_MS ATTEMPTS BEATS FLAKY_UNTIL    a watchdog around a service that sometimes hangs (section 27.9)
//!   kvlog beat BEATS FLAKY_UNTIL ATTEMPT                 that service
//! OPTIONS: --commit-every N (flush and fsync every N operations, default 1), --crash-after-bytes N (simulated power cut)
const std = @import("std");
const linux = std.os.linux;
const lib = @import("lib");
const sys = lib.sys;
const RealFile = lib.realfile.RealFile;
const Store = lib.wal.Store(RealFile, true);

const Opts = struct { commit_every: u32 = 1, crash_after: ?u64 = null };

fn usage(w: *std.Io.Writer) !u8 {
    try w.writeAll("usage: kvlog put|get|del|dump|recover|serve FILE ...   (see the chapter)\n");
    return 2;
}

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    var obuf: [4096]u8 = undefined;
    var ow = std.Io.File.stdout().writer(io, &obuf);
    const out = &ow.interface;
    var ebuf: [512]u8 = undefined;
    var ew = std.Io.File.stderr().writer(io, &ebuf);
    const code: u8 = run(init, out) catch |e| blk: {
        ew.interface.print("kvlog: {s}\n", .{@errorName(e)}) catch {};
        ew.interface.flush() catch {};
        break :blk 2;
    };
    try out.flush();
    linux.exit_group(code);
}

fn parseOpts(args: []const [:0]const u8) !Opts {
    var o: Opts = .{};
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        if (std.mem.eql(u8, args[i], "--commit-every") and i + 1 < args.len) {
            i += 1;
            o.commit_every = try std.fmt.parseInt(u32, args[i], 10);
        } else if (std.mem.eql(u8, args[i], "--crash-after-bytes") and i + 1 < args.len) {
            i += 1;
            o.crash_after = try std.fmt.parseInt(u64, args[i], 10);
        } else return error.BadOption;
    }
    return o;
}

fn run(init: std.process.Init, out: *std.Io.Writer) !u8 {
    const alloc = init.gpa;
    var all: std.ArrayList([:0]const u8) = .empty;
    defer all.deinit(alloc);
    var it = init.minimal.args.iterate();
    _ = it.next();
    while (it.next()) |a| try all.append(alloc, a);
    const args = all.items;
    if (args.len < 1) return usage(out);
    const cmd = args[0];

    if (std.mem.eql(u8, cmd, "beat")) return beat(args[1..]);
    if (std.mem.eql(u8, cmd, "watch")) return watch(out, args[1..]);
    if (args.len < 2) return usage(out);

    const path = args[1];
    const is_write = std.mem.eql(u8, cmd, "put") or std.mem.eql(u8, cmd, "del") or std.mem.eql(u8, cmd, "serve");
    var rest: []const [:0]const u8 = args[2..];
    var key: []const u8 = "";
    var value: []const u8 = "";
    if (std.mem.eql(u8, cmd, "put")) {
        if (rest.len < 2) return usage(out);
        key = rest[0];
        value = rest[1];
        rest = rest[2..];
    } else if (std.mem.eql(u8, cmd, "get") or std.mem.eql(u8, cmd, "del")) {
        if (rest.len < 1) return usage(out);
        key = rest[0];
        rest = rest[1..];
    }
    const opts = try parseOpts(rest);

    var file = try RealFile.open(path);
    defer file.close();
    file.crash_after = opts.crash_after;
    var store = try Store.open(alloc, &file, if (is_write) opts.commit_every else 1);
    defer store.deinit();

    if (std.mem.eql(u8, cmd, "put")) {
        try store.put(key, value);
        try store.flush();
    } else if (std.mem.eql(u8, cmd, "del")) {
        try store.del(key);
        try store.flush();
    } else if (std.mem.eql(u8, cmd, "get")) {
        if (store.get(key)) |v| try out.print("{s}\n", .{v}) else {
            try out.writeAll("(not found)\n");
            return 1;
        }
    } else if (std.mem.eql(u8, cmd, "dump")) {
        try dump(alloc, out, &store);
    } else if (std.mem.eql(u8, cmd, "recover")) {
        const r = store.report;
        try out.print("records {d}, kept {d} bytes, truncated {d} bytes ({s})\n", .{ r.records, r.kept_bytes, r.truncated_bytes, @tagName(r.reason) });
    } else if (std.mem.eql(u8, cmd, "serve")) {
        return serve(alloc, out, &store);
    } else return usage(out);
    return 0;
}

fn dump(alloc: std.mem.Allocator, out: *std.Io.Writer, store: *Store) !void {
    const keys = try store.sortedKeys(alloc);
    defer alloc.free(keys);
    for (keys) |k| try out.print("{s}={s}\n", .{ k, store.get(k).? });
}

/// Commands on standard input. Waits for input and for SIGTERM/SIGINT with one poll(), so a signal can never be missed
/// between "check the flag" and "start waiting" (the classic race of a plain flag set by a handler).
fn serve(alloc: std.mem.Allocator, out: *std.Io.Writer, store: *Store) !u8 {
    var set = linux.sigemptyset();
    linux.sigaddset(&set, .TERM);
    linux.sigaddset(&set, .INT);
    _ = try sys.check(linux.sigprocmask(linux.SIG.BLOCK, &set, null));
    const sfd: sys.Fd = @intCast(try sys.check(linux.signalfd(-1, &set, linux.SFD.CLOEXEC)));
    try out.writeAll("ready\n");
    try out.flush();

    var line: std.ArrayList(u8) = .empty;
    defer line.deinit(alloc);
    var buf: [4096]u8 = undefined;
    var why: []const u8 = "eof";
    var fds = [_]linux.pollfd{
        .{ .fd = 0, .events = linux.POLL.IN, .revents = 0 },
        .{ .fd = sfd, .events = linux.POLL.IN, .revents = 0 },
    };
    loop: while (true) {
        const rc = linux.poll(&fds, 2, -1);
        if (linux.errno(rc) == .INTR) continue;
        _ = try sys.check(rc);
        if (fds[1].revents & linux.POLL.IN != 0) { // a signal arrived: stop reading, finish what we have
            var si: linux.signalfd_siginfo = undefined;
            _ = try sys.read(sfd, std.mem.asBytes(&si));
            why = if (si.signo == @intFromEnum(linux.SIG.TERM)) "SIGTERM" else "SIGINT";
            break :loop;
        }
        if (fds[0].revents & (linux.POLL.IN | linux.POLL.HUP) != 0) {
            const n = try sys.read(0, &buf);
            if (n == 0) break :loop; // end of input
            try line.appendSlice(alloc, buf[0..n]);
            while (std.mem.indexOfScalar(u8, line.items, '\n')) |nl| {
                try command(alloc, out, store, line.items[0..nl]);
                line.replaceRange(alloc, 0, nl + 1, "") catch unreachable;
            }
            try out.flush();
        }
    }
    try store.flush();
    try out.print("bye ({s}): {d} records in the log\n", .{ why, store.map.count() });
    return 0;
}

fn command(alloc: std.mem.Allocator, out: *std.Io.Writer, store: *Store, line: []const u8) !void {
    var parts = std.mem.splitScalar(u8, line, ' ');
    const verb = parts.next() orelse "";
    if (std.mem.eql(u8, verb, "put")) {
        const k = parts.next() orelse return out.writeAll("error: put KEY VALUE\n");
        const v = parts.rest();
        store.put(k, v) catch |e| return out.print("error: {s}\n", .{@errorName(e)});
        try out.writeAll("ok\n");
    } else if (std.mem.eql(u8, verb, "get")) {
        const k = parts.next() orelse return out.writeAll("error: get KEY\n");
        if (store.get(k)) |v| try out.print("{s}\n", .{v}) else try out.writeAll("none\n");
    } else if (std.mem.eql(u8, verb, "del")) {
        const k = parts.next() orelse return out.writeAll("error: del KEY\n");
        store.del(k) catch |e| return out.print("error: {s}\n", .{@errorName(e)});
        try out.writeAll("ok\n");
    } else if (std.mem.eql(u8, verb, "flush")) {
        try store.flush();
        try out.writeAll("ok\n");
    } else if (std.mem.eql(u8, verb, "dump")) {
        try dump(alloc, out, store);
        try out.writeAll("end\n");
    } else try out.writeAll("error: unknown command\n");
}

// ---------------------------------------------------------------- the watchdog (section 27.9)

/// The service: it proves it is alive by writing one byte to standard output every 20 ms. A "flaky" one hangs after
/// its heartbeats unless this is attempt number FLAKY_UNTIL or later.
fn beat(args: []const [:0]const u8) !u8 {
    if (args.len < 3) return 2;
    const beats = try std.fmt.parseInt(u32, args[0], 10);
    const flaky_until = try std.fmt.parseInt(u32, args[1], 10);
    const attempt = try std.fmt.parseInt(u32, args[2], 10);
    var i: u32 = 0;
    while (i < beats) : (i += 1) {
        try sys.writeAll(1, ".");
        sys.sleepNs(20_000_000);
    }
    if (attempt < flaky_until) {
        while (true) _ = linux.pause(); // hung: alive, silent, useless
    }
    return 0;
}

fn watch(out: *std.Io.Writer, args: []const [:0]const u8) !u8 {
    if (args.len < 4) return 2;
    const timeout_ms = try std.fmt.parseInt(i32, args[0], 10);
    const max_attempts = try std.fmt.parseInt(u32, args[1], 10);
    var attempt: u32 = 1;
    while (attempt <= max_attempts) : (attempt += 1) {
        var fds: [2]i32 = undefined;
        _ = try sys.check(linux.pipe2(&fds, .{ .CLOEXEC = true }));
        const pid_rc = linux.fork();
        if (pid_rc == 0) { // the child: standard output becomes the heartbeat pipe, then become the service
            _ = linux.dup2(fds[1], 1);
            var num: [16:0]u8 = undefined;
            const attempt_z = std.fmt.bufPrintSentinel(&num, "{d}", .{attempt}, 0) catch unreachable;
            const argv = [_:null]?[*:0]const u8{ "kvlog", "beat", args[2], args[3], attempt_z.ptr };
            const envp = [_:null]?[*:0]const u8{};
            _ = linux.execve("/proc/self/exe", &argv, &envp);
            linux.exit_group(127);
        }
        const pid: i32 = @intCast(try sys.check(pid_rc));
        sys.close(fds[1]);
        defer sys.close(fds[0]);
        var beats: usize = 0;
        var rfds = [_]linux.pollfd{.{ .fd = fds[0], .events = linux.POLL.IN, .revents = 0 }};
        var killed = false;
        while (true) {
            const rc = linux.poll(&rfds, 1, timeout_ms);
            if (linux.errno(rc) == .INTR) continue;
            if (try sys.check(rc) == 0) { // no heartbeat for timeout_ms: it is hung, not slow
                _ = linux.kill(pid, .KILL);
                killed = true;
                break;
            }
            var b: [64]u8 = undefined;
            const n = try sys.read(fds[0], &b);
            if (n == 0) break; // the other end closed: the service ended
            beats += n;
        }
        var status: i32 = 0;
        _ = linux.wait4(pid, &status, 0, null);
        const st: u32 = @bitCast(status);
        if (killed) {
            try out.print("attempt {d}: {d} heartbeats, then {d} ms of silence: killed with signal {d}\n", .{ attempt, beats, timeout_ms, linux.W.TERMSIG(st) });
        } else if (linux.W.IFEXITED(st) and linux.W.EXITSTATUS(st) == 0) {
            try out.print("attempt {d}: {d} heartbeats, exited with status 0: healthy\n", .{ attempt, beats });
            return 0;
        } else {
            try out.print("attempt {d}: {d} heartbeats, then it died (status word {d})\n", .{ attempt, beats, st });
        }
        try out.flush();
    }
    try out.print("gave up after {d} attempts\n", .{max_attempts});
    return 1;
}
