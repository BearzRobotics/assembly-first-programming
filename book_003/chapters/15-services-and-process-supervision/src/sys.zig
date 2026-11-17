//! Tiny layer over raw Linux system calls (Zig 0.17.1: std.os.linux). Every call returns a usize that
//! is either a result or -errno; `check` turns that into a Zig error.
const std = @import("std");
pub const linux = std.os.linux;

pub const Error = error{
    WouldBlock,
    NoSuchProcess,
    Exists,
    NotSupported,
    Interrupted,
    ConnectionRefused,
    ConnectionReset,
    BrokenPipe,
    AddressInUse,
    TimedOut,
    PermissionDenied,
    NotFound,
    Invalid,
    Unexpected,
};

/// The errno of the most recent failed `check` (for messages).
pub var last_errno: linux.E = .SUCCESS;

pub fn check(rc: usize) Error!usize {
    const e = linux.errno(rc);
    if (e == .SUCCESS) return rc;
    last_errno = e;
    return switch (e) {
        .AGAIN => error.WouldBlock,
        .INTR => error.Interrupted,
        .CONNREFUSED => error.ConnectionRefused,
        .CONNRESET => error.ConnectionReset,
        .PIPE => error.BrokenPipe,
        .ADDRINUSE => error.AddressInUse,
        .TIMEDOUT => error.TimedOut,
        .PERM, .ACCES => error.PermissionDenied,
        .NOENT => error.NotFound,
        .SRCH => error.NoSuchProcess,
        .EXIST => error.Exists,
        .NOSYS, .OPNOTSUPP => error.NotSupported,
        .INVAL => error.Invalid,
        else => error.Unexpected,
    };
}

pub fn errName() []const u8 {
    return @tagName(last_errno);
}

pub fn writeAll(fd: i32, bytes: []const u8) void {
    var off: usize = 0;
    while (off < bytes.len) {
        const rc = linux.write(fd, bytes.ptr + off, bytes.len - off);
        switch (linux.errno(rc)) {
            .SUCCESS => off += rc,
            .INTR => {},
            else => return,
        }
    }
}

pub fn print(comptime fmt: []const u8, args: anytype) void {
    var buf: [4096]u8 = undefined;
    const s = std.fmt.bufPrint(&buf, fmt, args) catch buf[0..];
    writeAll(1, s);
}

pub fn eprint(comptime fmt: []const u8, args: anytype) void {
    var buf: [4096]u8 = undefined;
    const s = std.fmt.bufPrint(&buf, fmt, args) catch buf[0..];
    writeAll(2, s);
}

pub fn close(fd: i32) void {
    _ = linux.close(fd);
}

pub fn exit(code: u8) noreturn {
    linux.exit_group(code);
}

pub fn sleepMs(ms: u32) void {
    var ts: linux.timespec = .{ .sec = ms / 1000, .nsec = @as(isize, ms % 1000) * 1_000_000 };
    _ = linux.nanosleep(&ts, null);
}

/// fork(2): 0 in the child, the child's pid in the parent. In the child use only system calls (and your own code):
/// the Zig runtime is not reset, so no `std` facility that holds locks or threads may be assumed to work.
pub fn fork() Error!i32 {
    return @intCast(try check(linux.fork()));
}

/// Wait for one child; returns the raw wait status (decode with `exitCode`/`termSignal`).
pub fn waitFor(pid: i32) Error!u32 {
    while (true) {
        var st: i32 = 0;
        _ = check(linux.wait4(pid, &st, 0, null)) catch |e| switch (e) {
            error.Interrupted => continue,
            else => return e,
        };
        return @bitCast(st);
    }
}

pub fn exitCode(status: u32) ?u8 {
    return if (linux.W.IFEXITED(status)) linux.W.EXITSTATUS(status) else null;
}

pub fn pipe() Error![2]i32 {
    var fds: [2]i32 = undefined;
    _ = try check(linux.pipe2(&fds, .{ .CLOEXEC = true }));
    return fds;
}

pub fn read(fd: i32, buf: []u8) Error!usize {
    while (true) return check(linux.read(fd, buf.ptr, buf.len)) catch |e| switch (e) {
        error.Interrupted => continue,
        else => e,
    };
}

pub fn write(fd: i32, bytes: []const u8) Error!usize {
    return check(linux.write(fd, bytes.ptr, bytes.len));
}

/// Wait until fd is readable; false on timeout (timeout_ms < 0: forever).
pub fn pollIn(fd: i32, timeout_ms: i32) Error!bool {
    var p = [1]linux.pollfd{.{ .fd = fd, .events = linux.POLL.IN }};
    return (try check(linux.poll(&p, 1, timeout_ms))) > 0;
}

pub fn getpid() i32 {
    return @intCast(linux.getpid());
}

test "check maps errno" {
    const bad: usize = @bitCast(-@as(isize, @intFromEnum(linux.E.CONNREFUSED)));
    try std.testing.expectError(error.ConnectionRefused, check(bad));
    try std.testing.expectEqualStrings("CONNREFUSED", errName());
    try std.testing.expectEqual(@as(usize, 7), try check(7));
}

/// Milliseconds on the monotonic clock (not affected by the time of day being changed).
pub fn nowMs() u64 {
    var ts: linux.timespec = undefined;
    _ = linux.clock_gettime(linux.CLOCK.MONOTONIC, &ts);
    return @as(u64, @intCast(ts.sec)) * 1000 + @as(u64, @intCast(ts.nsec)) / 1_000_000;
}
