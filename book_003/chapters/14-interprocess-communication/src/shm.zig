//! Shared memory: one page that two processes see at once. Made with memfd_create (an anonymous file in memory)
//! and mmap(MAP_SHARED), then shared across fork. Then: what goes wrong without synchronization, and a futex mutex.
const std = @import("std");
const sys = @import("sys.zig");
const linux = sys.linux;

const Shared = extern struct {
    message: [64]u8,
    racy: u32, // incremented with a plain load/add/store
    atomic_count: u32, // incremented with an atomic add
    locked_count: u32, // incremented with a plain add under the futex mutex
    mutex: u32, // 0 unlocked, 1 locked, 2 locked with waiters
};

const rounds_racy = 5_000_000;
const rounds_locked = 200_000;

fn map(fd: i32, shared: bool) !*Shared {
    const addr = try sys.check(linux.mmap(null, 4096, .{ .READ = true, .WRITE = true }, .{ .TYPE = if (shared) .SHARED else .PRIVATE }, fd, 0));
    return @ptrFromInt(addr);
}

// ---- a futex mutex (Drepper's "Mutex 2"): the kernel is entered only when there is contention ---------------------

fn futexWait(addr: *u32, expected: u32) void {
    _ = linux.futex_4arg(addr, .{ .cmd = .WAIT, .private = false }, expected, null);
}

fn futexWake(addr: *u32) void {
    _ = linux.futex_3arg(addr, .{ .cmd = .WAKE, .private = false }, 1);
}

pub fn lock(m: *u32) void {
    if (@cmpxchgStrong(u32, m, 0, 1, .acquire, .monotonic) == null) return; // uncontended: no system call
    while (@atomicRmw(u32, m, .Xchg, 2, .acquire) != 0) futexWait(m, 2); // contended: sleep while it is 2
}

pub fn unlock(m: *u32) void {
    if (@atomicRmw(u32, m, .Xchg, 0, .release) == 2) futexWake(m); // somebody sleeps: wake one
}

fn work(s: *Shared) void {
    const racy: *volatile u32 = &s.racy;
    for (0..rounds_racy) |_| racy.* += 1; // load, add, store: another process can store in between
    for (0..rounds_racy) |_| _ = @atomicRmw(u32, &s.atomic_count, .Add, 1, .monotonic);
    for (0..rounds_locked) |_| {
        lock(&s.mutex);
        s.locked_count += 1; // a plain increment, protected by the mutex
        unlock(&s.mutex);
    }
}

pub fn main() !void {
    const fd: i32 = @intCast(try sys.check(linux.memfd_create("book3-ch14", linux.MFD.CLOEXEC)));
    _ = try sys.check(linux.ftruncate(fd, 4096));
    const s = try map(fd, true);
    const priv = try map(fd, false);

    // 1. the child writes into the shared page and into a private mapping of the same file
    var pid = try sys.fork();
    if (pid == 0) {
        const msg = "written by the child";
        @memcpy(s.message[0..msg.len], msg);
        const pmsg = "PRIVATE";
        @memcpy(priv.message[0..pmsg.len], pmsg); // a private mapping: copy-on-write, the file does not change
        sys.exit(0);
    }
    _ = try sys.waitFor(pid);
    sys.print("shared mapping:  the parent sees '{s}'\n", .{std.mem.sliceTo(&s.message, 0)});
    sys.print("private mapping: the parent still sees '{s}' (the child's PRIVATE stayed in the child)\n", .{std.mem.sliceTo(&priv.message, 0)});

    // 2. both processes hammer the same counters
    pid = try sys.fork();
    if (pid == 0) {
        work(s);
        sys.exit(0);
    }
    work(s);
    _ = try sys.waitFor(pid);
    sys.print("plain increments:  lost updates: {}\n", .{s.racy != 2 * rounds_racy});
    sys.print("atomic increments: {d}\n", .{s.atomic_count});
    sys.print("mutex increments:  {d}\n", .{s.locked_count});
}
