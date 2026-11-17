//! A thin layer over raw Linux system calls (Zig 0.17.1: std.os.linux). Every call returns a usize that is either a
//! result or -errno; `errno` turns that into the `linux.E` enum, `strerror` into the text the C library would print.
const std = @import("std");
pub const linux = std.os.linux;

pub fn errno(rc: usize) linux.E {
    return linux.errno(rc);
}

/// glibc's strerror text for the errors a utility meets (C locale). Anything else is shown by its number.
pub fn strerror(e: linux.E) []const u8 {
    return switch (e) {
        .NOENT => "No such file or directory",
        .ACCES => "Permission denied",
        .ISDIR => "Is a directory",
        .NOTDIR => "Not a directory",
        .PERM => "Operation not permitted",
        .PIPE => "Broken pipe",
        .NOSPC => "No space left on device",
        .INVAL => "Invalid argument",
        .LOOP => "Too many levels of symbolic links",
        .NAMETOOLONG => "File name too long",
        .MFILE => "Too many open files",
        .IO => "Input/output error",
        .BADF => "Bad file descriptor",
        .FBIG => "File too large",
        .NXIO => "No such device or address",
        .NODEV => "No such device",
        else => "Unknown error",
    };
}

pub fn open(path: [:0]const u8) usize {
    return linux.open(path.ptr, .{ .ACCMODE = .RDONLY, .CLOEXEC = true }, 0);
}

pub fn openWrite(path: [:0]const u8) usize {
    return linux.open(path.ptr, .{ .ACCMODE = .WRONLY, .CREAT = true, .TRUNC = true, .CLOEXEC = true }, 0o666);
}

pub fn close(fd: i32) void {
    _ = linux.close(fd);
}

/// read(2) retried on EINTR; returns bytes read (0 at end of file) or the errno.
pub fn read(fd: i32, buf: []u8) error{Errno}!usize {
    while (true) {
        const rc = linux.read(fd, buf.ptr, buf.len);
        switch (errno(rc)) {
            .SUCCESS => return rc,
            .INTR => continue,
            else => {
                last = errno(rc);
                return error.Errno;
            },
        }
    }
}

/// The errno of the most recent failed `read` or `writeAll` (for the message).
pub var last: linux.E = .SUCCESS;

pub fn writeAll(fd: i32, bytes: []const u8) error{Errno}!void {
    var off: usize = 0;
    while (off < bytes.len) {
        const rc = linux.write(fd, bytes.ptr + off, bytes.len - off);
        switch (errno(rc)) {
            .SUCCESS => off += rc,
            .INTR => {},
            else => {
                last = errno(rc);
                return error.Errno;
            },
        }
    }
}

pub fn eprint(comptime fmt: []const u8, args: anytype) void {
    var buf: [4096]u8 = undefined;
    const s = std.fmt.bufPrint(&buf, fmt, args) catch buf[0..];
    writeAll(2, s) catch {};
}

pub fn exit(code: u8) noreturn {
    linux.exit_group(code);
}

/// Put SIGPIPE back to its default action. Zig's start-up code ignores it (so a write to a closed pipe fails with EPIPE);
/// a Unix filter should instead die quietly by the signal, as `head` closing a pipe expects.
pub fn defaultSigpipe() void {
    const act: linux.Sigaction = .{ .handler = .{ .handler = linux.SIG.DFL }, .mask = linux.sigemptyset(), .flags = 0 };
    _ = linux.sigaction(.PIPE, &act, null);
}

pub fn environ(name: []const u8, env: [:null]const ?[*:0]const u8) ?[]const u8 {
    for (env) |e| {
        const s = std.mem.span(e orelse continue);
        if (s.len > name.len and s[name.len] == '=' and std.mem.eql(u8, s[0..name.len], name)) return s[name.len + 1 ..];
    }
    return null;
}
