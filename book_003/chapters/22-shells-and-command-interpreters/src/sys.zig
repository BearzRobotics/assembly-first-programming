//! Raw Linux system calls the shell needs, each wrapped to return a Zig error or a plain value (Zig 0.17.1: std.os.linux).
const std = @import("std");
pub const linux = std.os.linux;

pub const E = linux.E;

pub fn errno(rc: usize) E {
    return linux.errno(rc);
}

pub fn strerror(e: E) []const u8 {
    return switch (e) {
        .NOENT => "No such file or directory",
        .ACCES => "Permission denied",
        .ISDIR => "Is a directory",
        .NOTDIR => "Not a directory",
        .PERM => "Operation not permitted",
        .PIPE => "Broken pipe",
        .NOSPC => "No space left on device",
        .INVAL => "Invalid argument",
        .BADF => "Bad file descriptor",
        .NOEXEC => "Exec format error",
        .NOMEM => "Cannot allocate memory",
        .MFILE => "Too many open files",
        .SRCH => "No such process",
        .CHILD => "No child processes",
        else => "Unknown error",
    };
}

pub fn writeAll(fd: i32, bytes: []const u8) void {
    var off: usize = 0;
    while (off < bytes.len) {
        const rc = linux.write(fd, bytes.ptr + off, bytes.len - off);
        switch (errno(rc)) {
            .SUCCESS => off += rc,
            .INTR => {},
            else => return,
        }
    }
}

/// write(2) everything; false if it failed (a closed descriptor, a full disk).
pub fn writeOk(fd: i32, bytes: []const u8) bool {
    var off: usize = 0;
    while (off < bytes.len) {
        const rc = linux.write(fd, bytes.ptr + off, bytes.len - off);
        switch (errno(rc)) {
            .SUCCESS => off += rc,
            .INTR => {},
            else => return false,
        }
    }
    return true;
}

pub fn out(comptime fmt: []const u8, args: anytype) void {
    var buf: [4096]u8 = undefined;
    writeAll(1, std.fmt.bufPrint(&buf, fmt, args) catch buf[0..]);
}

pub fn err(comptime fmt: []const u8, args: anytype) void {
    var buf: [4096]u8 = undefined;
    writeAll(2, std.fmt.bufPrint(&buf, fmt, args) catch buf[0..]);
}

pub fn exit(code: u8) noreturn {
    linux.exit_group(code);
}

pub fn close(fd: i32) void {
    _ = linux.close(fd);
}

pub fn fork() error{Fork}!i32 {
    const rc = linux.fork();
    if (errno(rc) != .SUCCESS) return error.Fork;
    return @intCast(rc);
}

pub fn pipe() error{Pipe}![2]i32 {
    var fds: [2]i32 = undefined;
    if (errno(linux.pipe2(&fds, .{ .CLOEXEC = true })) != .SUCCESS) return error.Pipe;
    return fds;
}

/// dup2 that also clears close-on-exec on the new descriptor (pipe ends are created with it so they do not leak into commands).
pub fn dup2(old: i32, new: i32) bool {
    if (old == new) {
        const fl = linux.fcntl(old, linux.F.GETFD, 0);
        if (errno(fl) != .SUCCESS) return false;
        return errno(linux.fcntl(old, linux.F.SETFD, fl & ~@as(usize, linux.FD_CLOEXEC))) == .SUCCESS;
    }
    return errno(linux.dup2(old, new)) == .SUCCESS;
}

/// A copy of fd at the lowest free descriptor >= 10, close-on-exec (used to save a descriptor while a builtin runs with a redirection).
pub fn saveFd(fd: i32) ?i32 {
    const rc = linux.fcntl(fd, linux.F.DUPFD_CLOEXEC, 10);
    if (errno(rc) != .SUCCESS) return null;
    return @intCast(rc);
}

pub const OpenKind = enum { read, write, append };

pub fn open(path: [:0]const u8, kind: OpenKind) usize {
    return switch (kind) {
        .read => linux.open(path.ptr, .{ .ACCMODE = .RDONLY }, 0),
        .write => linux.open(path.ptr, .{ .ACCMODE = .WRONLY, .CREAT = true, .TRUNC = true }, 0o666),
        .append => linux.open(path.ptr, .{ .ACCMODE = .WRONLY, .CREAT = true, .APPEND = true }, 0o666),
    };
}

pub fn read(fd: i32, buf: []u8) usize {
    while (true) {
        const rc = linux.read(fd, buf.ptr, buf.len);
        switch (errno(rc)) {
            .SUCCESS => return rc,
            .INTR => continue,
            else => return 0,
        }
    }
}

pub fn getpid() i32 {
    return @intCast(linux.getpid());
}

pub fn setpgid(pid: i32, pgid: i32) void {
    _ = linux.setpgid(pid, pgid);
}

const TIOCGPGRP = 0x540f;
const TIOCSPGRP = 0x5410;
const TCGETS = 0x5401;

pub fn isatty(fd: i32) bool {
    var t: [64]u8 = undefined;
    return errno(linux.ioctl(fd, TCGETS, @intFromPtr(&t))) == .SUCCESS;
}

pub fn tcsetpgrp(fd: i32, pgid: i32) void {
    var p: i32 = pgid;
    _ = linux.ioctl(fd, TIOCSPGRP, @intFromPtr(&p));
}

pub fn tcgetpgrp(fd: i32) i32 {
    var p: i32 = 0;
    _ = linux.ioctl(fd, TIOCGPGRP, @intFromPtr(&p));
    return p;
}

pub const Wait = struct { pid: i32, status: u32 };

/// wait4 for one pid (or -1 for any child). Null when there is nothing to wait for or (WNOHANG) nothing has changed.
pub fn wait(pid: i32, flags: u32) ?Wait {
    while (true) {
        var st: i32 = 0;
        const rc = linux.wait4(pid, &st, flags, null);
        switch (errno(rc)) {
            .SUCCESS => {
                if (rc == 0) return null;
                return .{ .pid = @intCast(rc), .status = @bitCast(st) };
            },
            .INTR => continue,
            else => return null,
        }
    }
}

pub fn kill(pid: i32, sig: linux.SIG) bool {
    return errno(linux.kill(pid, sig)) == .SUCCESS;
}

pub fn chdir(path: [:0]const u8) E {
    return errno(linux.chdir(path.ptr));
}

pub fn getcwd(buf: []u8) ?[]const u8 {
    const rc = linux.getcwd(buf.ptr, buf.len);
    if (errno(rc) != .SUCCESS) return null;
    return std.mem.sliceTo(buf, 0);
}

pub fn setSignal(sig: linux.SIG, how: enum { ignore, default }) void {
    const act: linux.Sigaction = .{
        .handler = .{ .handler = if (how == .ignore) linux.SIG.IGN else linux.SIG.DFL },
        .mask = linux.sigemptyset(),
        .flags = 0,
    };
    _ = linux.sigaction(sig, &act, null);
}

pub fn accessExec(path: [:0]const u8) bool {
    return errno(linux.access(path.ptr, linux.X_OK)) == .SUCCESS;
}

pub fn isDir(path: [:0]const u8) bool {
    var st: linux.Statx = undefined;
    if (errno(linux.statx(linux.AT.FDCWD, path.ptr, 0, .{ .TYPE = true }, &st)) != .SUCCESS) return false;
    return (st.mode & 0o170000) == 0o040000;
}

/// Names in a directory (not . and ..), unsorted; the caller sorts. Null when it cannot be opened.
pub fn listDir(arena: std.mem.Allocator, path: [:0]const u8) ?[]const []const u8 {
    const rc = linux.open(path.ptr, .{ .ACCMODE = .RDONLY, .DIRECTORY = true, .CLOEXEC = true }, 0);
    if (errno(rc) != .SUCCESS) return null;
    const fd: i32 = @intCast(rc);
    defer close(fd);
    var names: std.ArrayList([]const u8) = .empty;
    var buf: [8192]u8 align(8) = undefined;
    while (true) {
        const n = linux.getdents64(fd, &buf, buf.len);
        if (errno(n) != .SUCCESS or n == 0) break;
        var pos: usize = 0;
        while (pos < n) {
            const rec: *align(1) const linux.dirent64 = @ptrCast(&buf[pos]);
            const name_ptr: [*:0]const u8 = @ptrCast(&buf[pos + @offsetOf(linux.dirent64, "name")]);
            pos += rec.reclen;
            const name = std.mem.span(name_ptr);
            if (std.mem.eql(u8, name, ".") or std.mem.eql(u8, name, "..")) continue;
            names.append(arena, arena.dupe(u8, name) catch return null) catch return null;
        }
    }
    return names.items;
}
