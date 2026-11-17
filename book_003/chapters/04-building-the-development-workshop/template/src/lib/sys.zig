//! sys.zig: a thin, honest layer over the Linux system calls (Book 3, Chapter 2).
//! Each wrapper makes exactly one system call and turns the kernel's `-errno` into a Zig error. No allocation, no libc.
const std = @import("std");
const linux = std.os.linux;

/// The errors this layer names. Everything else is `Unexpected` (the raw number is available from `errnoOf`).
pub const Error = error{
    Perm,
    NoEnt,
    Intr,
    Io,
    BadF,
    Again,
    NoMem,
    Acces,
    Fault,
    Exist,
    NotDir,
    IsDir,
    Inval,
    MFile,
    NotTty,
    NoSpc,
    Pipe,
    Unexpected,
};

/// The errno of a raw system-call result (`.SUCCESS` when it is not an error).
pub fn errnoOf(rc: usize) linux.E {
    return linux.errno(rc);
}

/// Converts a raw result into a value or a Zig error. The kernel reports an error as a result in -4095..-1.
pub fn check(rc: usize) Error!usize {
    return switch (linux.errno(rc)) {
        .SUCCESS => rc,
        .PERM => error.Perm,
        .NOENT => error.NoEnt,
        .INTR => error.Intr,
        .IO => error.Io,
        .BADF => error.BadF,
        .AGAIN => error.Again,
        .NOMEM => error.NoMem,
        .ACCES => error.Acces,
        .FAULT => error.Fault,
        .EXIST => error.Exist,
        .NOTDIR => error.NotDir,
        .ISDIR => error.IsDir,
        .INVAL => error.Inval,
        .MFILE => error.MFile,
        .NOTTY => error.NotTty,
        .NOSPC => error.NoSpc,
        .PIPE => error.Pipe,
        else => error.Unexpected,
    };
}

pub const fd_t = i32;

/// open(2). `path` must be NUL-terminated.
pub fn open(path: [*:0]const u8, flags: linux.O, mode: linux.mode_t) Error!fd_t {
    return @intCast(try check(linux.open(path, flags, mode)));
}
/// close(2).
pub fn close(fd: fd_t) void {
    _ = linux.close(fd);
}
/// read(2): returns the number of bytes read (0 at end of file).
pub fn read(fd: fd_t, buf: []u8) Error!usize {
    return check(linux.read(fd, buf.ptr, buf.len));
}
/// write(2): returns the number of bytes written, which may be less than `buf.len`.
pub fn write(fd: fd_t, buf: []const u8) Error!usize {
    return check(linux.write(fd, buf.ptr, buf.len));
}
/// Writes all of `buf`, repeating after a short write.
pub fn writeAll(fd: fd_t, buf: []const u8) Error!void {
    var done: usize = 0;
    while (done < buf.len) done += try write(fd, buf[done..]);
}
/// dup(2).
pub fn dup(fd: fd_t) Error!fd_t {
    return @intCast(try check(linux.dup(fd)));
}
/// pipe2(2): returns { read end, write end }.
pub fn pipe(flags: linux.O) Error![2]fd_t {
    var fds: [2]fd_t = undefined;
    _ = try check(linux.pipe2(&fds, flags));
    return fds;
}
/// mmap(2) for anonymous private memory.
pub fn mapAnon(len: usize, prot: linux.PROT) Error![]align(4096) u8 {
    const rc = linux.mmap(null, len, prot, .{ .TYPE = .PRIVATE, .ANONYMOUS = true }, -1, 0);
    const addr = try check(rc);
    return @as([*]align(4096) u8, @ptrFromInt(addr))[0..len];
}
/// munmap(2).
pub fn unmap(mem: []align(4096) const u8) void {
    _ = linux.munmap(mem.ptr, mem.len);
}
/// mprotect(2).
pub fn protect(mem: []align(4096) const u8, prot: linux.PROT) Error!void {
    _ = try check(linux.mprotect(mem.ptr, mem.len, prot));
}

test "a missing file is NoEnt, not -1" {
    try std.testing.expectError(error.NoEnt, open("/nonexistent/file", .{ .ACCMODE = .RDONLY }, 0));
}
test "write to a closed descriptor is BadF" {
    try std.testing.expectError(error.BadF, write(999, "x"));
}
test "pipe, write, read" {
    const p = try pipe(.{});
    defer close(p[0]);
    defer close(p[1]);
    try writeAll(p[1], "abc");
    var buf: [8]u8 = undefined;
    const n = try read(p[0], &buf);
    try std.testing.expectEqualStrings("abc", buf[0..n]);
}
test "anonymous memory is zero filled and writable" {
    const m = try mapAnon(4096, .{ .READ = true, .WRITE = true });
    defer unmap(m);
    try std.testing.expectEqual(@as(u8, 0), m[100]);
    m[100] = 7;
    try std.testing.expectEqual(@as(u8, 7), m[100]);
}
