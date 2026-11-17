//! pool_demo          four threads and a shared counter: with a mutex, with an atomic, and a thread pool doing real work
//! pool_demo race     the same counter with NO protection: lost updates (the number differs from run to run)
const std = @import("std");
const lib = @import("lib");
const futex = lib.futex;
const pool = lib.pool;

const threads_n = 4;
const per_thread = 200_000;

const Counters = struct {
    mutex: futex.Mutex = .{},
    locked: u64 = 0,
    atomic: std.atomic.Value(u64) = .init(0),
    plain: u64 = 0,
};

fn withMutex(c: *Counters) void {
    for (0..per_thread) |_| {
        c.mutex.lock();
        c.locked += 1;
        c.mutex.unlock();
    }
}

fn withAtomic(c: *Counters) void {
    for (0..per_thread) |_| _ = c.atomic.fetchAdd(1, .monotonic);
}

fn withNothing(c: *Counters) void {
    const p: *volatile u64 = &c.plain; // volatile: keep the compiler from folding the loop into one add
    for (0..per_thread) |_| p.* += 1;
}

fn runThreads(comptime f: anytype, c: *Counters) !void {
    var ts: [threads_n]std.Thread = undefined;
    for (&ts) |*t| t.* = try std.Thread.spawn(.{}, f, .{c});
    for (ts) |t| t.join();
}

const Square = struct {
    n: u64,
    result: u64 = 0,
};

fn square(ctx: *anyopaque) void {
    const s: *Square = @ptrCast(@alignCast(ctx));
    s.result = s.n * s.n;
}

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const gpa = init.gpa;
    var obuf: [4096]u8 = undefined;
    var ow = std.Io.File.stdout().writer(io, &obuf);
    const out = &ow.interface;
    defer out.flush() catch {};

    var it = init.minimal.args.iterate();
    _ = it.next();
    const race = if (it.next()) |a| std.mem.eql(u8, a, "race") else false;

    var c: Counters = .{};
    const expected: u64 = threads_n * per_thread;
    if (race) {
        try runThreads(withNothing, &c);
        try out.print("expected {d}, got {d}; lost {d} updates (differs every run)\n", .{ expected, c.plain, expected - c.plain });
        return;
    }
    try out.print("{d} threads x {d} increments = {d} expected\n", .{ threads_n, per_thread, expected });
    try runThreads(withMutex, &c);
    try out.print("futex mutex: {d}\n", .{c.locked});
    try runThreads(withAtomic, &c);
    try out.print("atomic add:  {d}\n", .{c.atomic.load(.monotonic)});

    // a pool: 1000 tasks (the squares of 1..1000), 4 workers, a queue of 16
    const p = try pool.Pool.init(gpa, 4, 16);
    defer p.deinit();
    const jobs = try gpa.alloc(Square, 1000);
    defer gpa.free(jobs);
    for (jobs, 0..) |*j, i| {
        j.* = .{ .n = i + 1 };
        p.submit(square, j);
    }
    p.wait();
    var sum: u64 = 0;
    for (jobs) |j| sum += j.result;
    try out.print("pool: sum of squares 1..1000 = {d}\n", .{sum});
}
