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

/// Milliseconds on the monotonic clock.
pub fn nowMs() u64 {
    var ts: linux.timespec = undefined;
    _ = linux.clock_gettime(.MONOTONIC, &ts);
    return @as(u64, @intCast(ts.sec)) * 1000 + @as(u64, @intCast(ts.nsec)) / 1_000_000;
}

test "check turns -ENOENT into an error and keeps the errno" {
    const rc = linux.openat(linux.AT.FDCWD, "/definitely/not/here", .{ .ACCMODE = .RDONLY }, 0);
    try std.testing.expectError(error.Syscall, check(rc));
    try std.testing.expectEqual(linux.E.NOENT, last_errno);
}

test "readFile reads /proc/self/stat" {
    var buf: [1024]u8 = undefined;
    const s = try readFile("/proc/self/stat", &buf);
    try std.testing.expect(s.len > 20);
}
