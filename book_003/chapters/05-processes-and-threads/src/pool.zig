//! A fixed-size thread pool: N worker threads take tasks from one bounded queue.
//! Built on futex.zig (Mutex, Condition) so every wait in it is visible in this chapter's own code.
const std = @import("std");
const futex = @import("futex.zig");

pub const Task = struct {
    func: *const fn (ctx: *anyopaque) void,
    ctx: *anyopaque,
};

pub const Pool = struct {
    mutex: futex.Mutex = .{},
    not_empty: futex.Condition = .{}, // workers wait here for work
    not_full: futex.Condition = .{}, // submitters wait here when the queue is full
    idle: futex.Condition = .{}, // wait() sleeps here until everything submitted has finished
    queue: []Task,
    head: usize = 0,
    len: usize = 0,
    running: usize = 0, // tasks taken by a worker and not finished
    stop: bool = false,
    threads: []std.Thread,
    gpa: std.mem.Allocator,

    pub fn init(gpa: std.mem.Allocator, n_threads: usize, queue_capacity: usize) !*Pool {
        const p = try gpa.create(Pool);
        errdefer gpa.destroy(p);
        p.* = .{ .queue = try gpa.alloc(Task, queue_capacity), .threads = try gpa.alloc(std.Thread, n_threads), .gpa = gpa };
        var started: usize = 0;
        errdefer {
            p.shutdown(started);
            gpa.free(p.queue);
            gpa.free(p.threads);
        }
        while (started < n_threads) : (started += 1) p.threads[started] = try std.Thread.spawn(.{}, worker, .{p});
        return p;
    }

    /// Finish what is queued, stop the workers, free everything.
    pub fn deinit(p: *Pool) void {
        p.shutdown(p.threads.len);
        const gpa = p.gpa;
        gpa.free(p.queue);
        gpa.free(p.threads);
        gpa.destroy(p);
    }

    fn shutdown(p: *Pool, n_started: usize) void {
        p.mutex.lock();
        p.stop = true;
        p.not_empty.broadcast();
        p.mutex.unlock();
        for (p.threads[0..n_started]) |t| t.join();
    }

    /// Queue a task; blocks while the queue is full.
    pub fn submit(p: *Pool, func: *const fn (*anyopaque) void, ctx: *anyopaque) void {
        p.mutex.lock();
        defer p.mutex.unlock();
        while (p.len == p.queue.len) p.not_full.wait(&p.mutex);
        p.queue[(p.head + p.len) % p.queue.len] = .{ .func = func, .ctx = ctx };
        p.len += 1;
        p.not_empty.signal();
    }

    /// Block until the queue is empty and no task is running.
    pub fn wait(p: *Pool) void {
        p.mutex.lock();
        defer p.mutex.unlock();
        while (p.len > 0 or p.running > 0) p.idle.wait(&p.mutex);
    }
};

fn worker(p: *Pool) void {
    p.mutex.lock();
    while (true) {
        while (p.len == 0 and !p.stop) p.not_empty.wait(&p.mutex);
        if (p.len == 0 and p.stop) break;
        const t = p.queue[p.head];
        p.head = (p.head + 1) % p.queue.len;
        p.len -= 1;
        p.running += 1;
        p.not_full.signal();
        p.mutex.unlock();
        t.func(t.ctx); // run the task WITHOUT holding the lock
        p.mutex.lock();
        p.running -= 1;
        if (p.len == 0 and p.running == 0) p.idle.broadcast();
    }
    p.mutex.unlock();
}

const Sum = struct {
    total: std.atomic.Value(u64) = .init(0),
    n: u64,
};

fn addSquare(ctx: *anyopaque) void {
    const s: *Sum = @ptrCast(@alignCast(ctx));
    _ = s.total.fetchAdd(s.n * s.n, .monotonic);
}

test "a pool runs every task exactly once" {
    const gpa = std.testing.allocator;
    const p = try Pool.init(gpa, 4, 8);
    defer p.deinit();
    var sums: [100]Sum = undefined;
    var total: std.atomic.Value(u64) = .init(0);
    _ = &total;
    for (&sums, 0..) |*s, i| {
        s.* = .{ .n = i + 1 };
        p.submit(addSquare, s);
    }
    p.wait();
    var expected: u64 = 0;
    var got: u64 = 0;
    for (sums, 0..) |s, i| {
        expected += (i + 1) * (i + 1);
        got += s.total.load(.monotonic);
    }
    try std.testing.expectEqual(expected, got);
    try std.testing.expectEqual(@as(u64, 338350), got);
}
