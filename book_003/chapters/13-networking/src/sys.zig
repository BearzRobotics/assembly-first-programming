//! Tiny layer over raw Linux system calls (Zig 0.17.1: std.os.linux). Every call returns a usize that
//! is either a result or -errno; `check` turns that into a Zig error.
const std = @import("std");
pub const linux = std.os.linux;

pub const Error = error{
    WouldBlock,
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

test "check maps errno" {
    const bad: usize = @bitCast(-@as(isize, @intFromEnum(linux.E.CONNREFUSED)));
    try std.testing.expectError(error.ConnectionRefused, check(bad));
    try std.testing.expectEqualStrings("CONNREFUSED", errName());
    try std.testing.expectEqual(@as(usize, 7), try check(7));
}
