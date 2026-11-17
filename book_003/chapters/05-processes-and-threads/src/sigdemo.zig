//! sigdemo: signals. A handler, blocking and pending, "standard signals do not queue", and what cannot be caught.
const std = @import("std");
const linux = std.os.linux;
const lib = @import("lib");
const sys = lib.sys;

var hits: std.atomic.Value(u32) = .init(0);

// Runs in the middle of whatever the program was doing: it may only do async-signal-safe things (here: one atomic add).
fn onUsr1(_: linux.SIG) callconv(.c) void {
    _ = hits.fetchAdd(1, .monotonic);
}

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    var obuf: [4096]u8 = undefined;
    var ow = std.Io.File.stdout().writer(io, &obuf);
    const out = &ow.interface;
    defer out.flush() catch {};

    const me = linux.getpid();

    // 1. install a handler, send ourselves the signal
    const act: linux.Sigaction = .{ .handler = .{ .handler = onUsr1 }, .mask = linux.sigemptyset(), .flags = 0 };
    _ = try sys.check(linux.sigaction(.USR1, &act, null));
    _ = try sys.check(linux.kill(me, .USR1));
    try out.print("1. handler installed, kill(self, SIGUSR1): the handler ran {d} time(s)\n", .{hits.load(.monotonic)});

    // 2. block the signal, send it twice, look at the kernel's bookkeeping, unblock
    var set = linux.sigemptyset();
    linux.sigaddset(&set, .USR1);
    var old: linux.sigset_t = undefined;
    _ = try sys.check(linux.sigprocmask(linux.SIG.BLOCK, &set, &old));
    hits.store(0, .monotonic);
    _ = try sys.check(linux.kill(me, .USR1));
    _ = try sys.check(linux.kill(me, .USR1));
    try out.print("2. SIGUSR1 blocked, sent twice: pending={}, handler ran {d} time(s)\n", .{ try pendingUsr1(), hits.load(.monotonic) });
    _ = try sys.check(linux.sigprocmask(linux.SIG.SETMASK, &old, null)); // unblock: the pending signal is delivered now
    try out.print("   unblocked: pending={}, handler ran {d} time(s)  (two sent, one delivered: standard signals do not queue)\n", .{ try pendingUsr1(), hits.load(.monotonic) });

    // 3. SIGKILL and SIGSTOP cannot be caught, blocked or ignored: the kernel refuses (we call it by hand, std asserts first)
    const rc = linux.syscall4(.rt_sigaction, @intFromEnum(linux.SIG.KILL), @intFromPtr(&act), 0, 8);
    try out.print("3. sigaction(SIGKILL) fails with {s}\n", .{@tagName(linux.errno(rc))});

    // 4. signal 0 sends nothing: it only asks "does this process exist, and may I signal it?"
    const alive = linux.errno(linux.kill(me, @enumFromInt(0)));
    const gone = linux.errno(linux.kill(0x3ffffff, @enumFromInt(0)));
    try out.print("4. kill(self, 0) -> {s}; kill(no such pid, 0) -> {s}\n", .{ @tagName(alive), @tagName(gone) });
}

/// Is SIGUSR1 pending for the process? The kernel shows the mask in /proc/self/status (ShdPnd: signals sent to the process).
fn pendingUsr1() !bool {
    var buf: [4096]u8 = undefined;
    const st = try sys.readFile("/proc/self/status", &buf);
    const v = lib.procfs.statusField(st, "ShdPnd") orelse return error.NoField;
    const mask = try std.fmt.parseInt(u64, v, 16);
    return (mask >> (@intFromEnum(linux.SIG.USR1) - 1)) & 1 == 1;
}
