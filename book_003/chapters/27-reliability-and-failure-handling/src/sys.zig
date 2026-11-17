//! The few Linux system calls this chapter needs, as Zig functions that return errors.
//! Raw calls (std.os.linux) return a usize that is either a result or -errno in disguise.
const std = @import("std");
const linux = std.os.linux;

/// Every way a call in this file can fail. Anything the kernel can say that is not listed becomes `Unexpected`.
pub const Error = error{
    AccessDenied,
    NotFound,
    Exists,
    NoSpace,
    IoError,
    Interrupted,
    WouldBlock,
    BrokenPipe,
    BadDescriptor,
    InvalidArgument,
    TooManyOpenFiles,
    Unexpected,
};

pub fn check(rc: usize) Error!usize {
    return switch (linux.errno(rc)) {
        .SUCCESS => rc,
        .ACCES, .PERM, .ROFS => error.AccessDenied,
        .NOENT => error.NotFound,
        .EXIST => error.Exists,
        .NOSPC, .DQUOT => error.NoSpace,
        .IO => error.IoError,
        .INTR => error.Interrupted,
        .AGAIN => error.WouldBlock,
        .PIPE => error.BrokenPipe,
        .BADF => error.BadDescriptor,
        .INVAL => error.InvalidArgument,
        .MFILE, .NFILE => error.TooManyOpenFiles,
        else => error.Unexpected,
    };
}

pub const Fd = i32;

pub fn open(path: [:0]const u8, flags: linux.O, mode: u32) Error!Fd {
    return @intCast(try check(linux.open(path.ptr, flags, mode)));
}
pub fn close(fd: Fd) void {
    _ = linux.close(fd);
}
pub fn write(fd: Fd, bytes: []const u8) Error!usize {
    return check(linux.write(fd, bytes.ptr, bytes.len));
}
pub fn read(fd: Fd, buf: []u8) Error!usize {
    return check(linux.read(fd, buf.ptr, buf.len));
}
pub fn pread(fd: Fd, buf: []u8, off: u64) Error!usize {
    return check(linux.pread(fd, buf.ptr, buf.len, @intCast(off)));
}
pub fn fsync(fd: Fd) Error!void {
    _ = try check(linux.fsync(fd));
}
pub fn ftruncate(fd: Fd, len: u64) Error!void {
    _ = try check(linux.ftruncate(fd, @intCast(len)));
}
pub fn fileSize(fd: Fd) Error!u64 {
    const rc = linux.lseek(fd, 0, linux.SEEK.END);
    return check(rc);
}
pub fn rename(from: [:0]const u8, to: [:0]const u8) Error!void {
    _ = try check(linux.rename(from.ptr, to.ptr));
}
pub fn unlink(path: [:0]const u8) Error!void {
    _ = try check(linux.unlink(path.ptr));
}

/// Write all of `bytes`, repeating after a short write and after EINTR (a write may do either; see section 27.4).
pub fn writeAll(fd: Fd, bytes: []const u8) Error!void {
    var done: usize = 0;
    while (done < bytes.len) {
        done += write(fd, bytes[done..]) catch |e| switch (e) {
            error.Interrupted => continue,
            else => return e,
        };
    }
}

pub fn nowNs() u64 {
    var ts: linux.timespec = undefined;
    _ = linux.clock_gettime(.MONOTONIC, &ts);
    return @as(u64, @intCast(ts.sec)) * 1_000_000_000 + @as(u64, @intCast(ts.nsec));
}

pub fn sleepNs(ns: u64) void {
    var req: linux.timespec = .{ .sec = @intCast(ns / 1_000_000_000), .nsec = @intCast(ns % 1_000_000_000) };
    var rem: linux.timespec = undefined;
    while (linux.errno(linux.nanosleep(&req, &rem)) == .INTR) req = rem;
}
