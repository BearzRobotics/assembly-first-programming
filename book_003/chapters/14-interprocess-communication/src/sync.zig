//! Two more tools: eventfd (a counter in a file descriptor, usable with poll and epoll) and flock (advisory file locks).
//! `sync PATH` uses PATH as the lock file.
const std = @import("std");
const sys = @import("sys.zig");
const linux = sys.linux;

const LOCK_EX = 2;
const LOCK_NB = 4;
const LOCK_UN = 8;

fn readU64(fd: i32) !u64 {
    var v: u64 = 0;
    _ = try sys.check(linux.read(fd, @ptrCast(&v), 8));
    return v;
}

fn writeU64(fd: i32, v: u64) !void {
    var x = v;
    _ = try sys.check(linux.write(fd, @ptrCast(&x), 8));
}

fn counters() !void {
    // counter mode: reading returns the whole count and resets it to zero
    const c: i32 = @intCast(try sys.check(linux.eventfd(0, linux.EFD.NONBLOCK | linux.EFD.CLOEXEC)));
    try writeU64(c, 1);
    try writeU64(c, 2);
    sys.print("counter mode: wrote 1 and 2, one read returned {d}\n", .{try readU64(c)});
    if (readU64(c)) |_| sys.print("second read: ok?!\n", .{}) else |e| sys.print("second read: {s}\n", .{@errorName(e)});
    sys.close(c);

    // semaphore mode: each read takes exactly one unit
    const s: i32 = @intCast(try sys.check(linux.eventfd(0, linux.EFD.SEMAPHORE | linux.EFD.NONBLOCK | linux.EFD.CLOEXEC)));
    try writeU64(s, 3);
    var taken: u32 = 0;
    while (readU64(s)) |v| : (taken += 1) std.debug.assert(v == 1) else |_| {}
    sys.print("semaphore mode: wrote 3, took {d} units of 1 each, then the read would block\n", .{taken});
    sys.close(s);
}

fn tryLock(path: [:0]const u8) u8 {
    const fd: i32 = @intCast(sys.check(linux.open(path.ptr, .{ .ACCMODE = .RDWR }, 0)) catch return 2);
    // a new open file description: a lock held through the parent's description conflicts with it
    return if (sys.check(linux.flock(fd, LOCK_EX | LOCK_NB))) |_| 0 else |e| if (e == error.WouldBlock) 1 else 2;
}

fn locks(path: [:0]const u8) !void {
    const fd: i32 = @intCast(try sys.check(linux.open(path.ptr, .{ .ACCMODE = .RDWR, .CREAT = true, .CLOEXEC = true }, 0o600)));
    defer _ = linux.unlink(path.ptr);
    _ = try sys.check(linux.flock(fd, LOCK_EX));
    var pid = try sys.fork();
    if (pid == 0) sys.exit(tryLock(path));
    var st = try sys.waitFor(pid);
    sys.print("lock held by the parent: the child's non-blocking flock gets {s}\n", .{if (sys.exitCode(st).? == 1) "EWOULDBLOCK" else "something else"});
    _ = try sys.check(linux.flock(fd, LOCK_UN));
    pid = try sys.fork();
    if (pid == 0) sys.exit(tryLock(path));
    st = try sys.waitFor(pid);
    sys.print("after the parent unlocked: the child's flock {s}\n", .{if (sys.exitCode(st).? == 0) "succeeds" else "fails"});
    // the lock belongs to the open file description: it vanishes when the last descriptor for it is closed,
    // so a holder that crashes does not leave the lock behind. A lock is advisory: only programs that ask are stopped.
}

pub fn main(init: std.process.Init) !void {
    var it = init.minimal.args.iterate();
    _ = it.next();
    const path = it.next() orelse sys.exit(2);
    try counters();
    try locks(path);
}
