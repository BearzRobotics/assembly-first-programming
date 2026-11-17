//! shared: the same page seen by two processes. MAP_PRIVATE copies on write; MAP_SHARED does not. Then a file mapping.
const std = @import("std");
const linux = std.os.linux;
const lib = @import("lib");
const sys = lib.sys;

fn childWrites(page: *volatile u8, value: u8) void {
    const pid: i32 = @intCast(linux.fork());
    if (pid == 0) {
        page.* = value;
        linux.exit_group(0);
    }
    var st: i32 = 0;
    _ = linux.wait4(pid, &st, 0, null);
}

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    var obuf: [4096]u8 = undefined;
    var ow = std.Io.File.stdout().writer(io, &obuf);
    const out = &ow.interface;
    defer out.flush() catch {};
    const ps = sys.pageSize();

    // 1. the same experiment with two kinds of anonymous memory
    inline for (.{ .{ "MAP_PRIVATE", linux.MAP_TYPE.PRIVATE }, .{ "MAP_SHARED ", linux.MAP_TYPE.SHARED } }) |kind| {
        const m = try sys.mmap(ps, .{ .READ = true, .WRITE = true }, .{ .TYPE = kind[1], .ANONYMOUS = true }, -1, 0);
        defer sys.munmap(m);
        const page: *volatile u8 = &m[0];
        page.* = 1;
        childWrites(page, 2);
        try out.print("1. {s}: the parent wrote 1, the child wrote 2; the parent now reads {d}\n", .{ kind[0], page.* });
    }

    // 2. a memory file (memfd): an anonymous file that two mappings can share, here in one process
    const fd: i32 = @intCast(try sys.check(linux.memfd_create("chapter6", 0)));
    defer _ = linux.close(fd);
    _ = try sys.check(linux.ftruncate(fd, @intCast(ps)));
    const a = try sys.mmap(ps, .{ .READ = true, .WRITE = true }, .{ .TYPE = .SHARED }, fd, 0);
    const b = try sys.mmap(ps, .{ .READ = true, .WRITE = true }, .{ .TYPE = .SHARED }, fd, 0);
    defer sys.munmap(a);
    defer sys.munmap(b);
    a[0] = 'Z';
    try out.print("2. two mappings of one memfd are at different addresses ({}) and show the same byte: {c}\n", .{ @intFromPtr(a.ptr) != @intFromPtr(b.ptr), b[0] });

    // 3. a real file, mapped: writing through memory changes the file; MAP_PRIVATE does not
    const path = "shared-demo.txt";
    const wfd: i32 = @intCast(try sys.check(linux.openat(linux.AT.FDCWD, path, .{ .ACCMODE = .RDWR, .CREAT = true, .TRUNC = true }, 0o644)));
    defer _ = linux.unlinkat(linux.AT.FDCWD, path, 0);
    defer _ = linux.close(wfd);
    try sys.writeAll(wfd, "hello world\n");
    const sh = try sys.mmap(ps, .{ .READ = true, .WRITE = true }, .{ .TYPE = .SHARED }, wfd, 0);
    defer sys.munmap(sh);
    const pr = try sys.mmap(ps, .{ .READ = true, .WRITE = true }, .{ .TYPE = .PRIVATE }, wfd, 0);
    defer sys.munmap(pr);
    pr[0] = 'P'; // a private copy of the page: never written back to the file
    try out.print("3. file says \"{s}\"; ", .{try readBack(wfd)});
    sh[0] = 'J'; // the page cache page itself: the file changes, with no write() call
    try out.print("after sh[0] = 'J' through MAP_SHARED it says \"{s}\"; the private mapping still shows {c}{c} (its own copy)\n", .{ try readBack(wfd), pr[0], pr[1] });
}

var rb: [64]u8 = undefined;
fn readBack(fd: i32) ![]const u8 {
    const n = try sys.check(linux.pread(fd, &rb, 5, 0));
    return rb[0..n];
}
