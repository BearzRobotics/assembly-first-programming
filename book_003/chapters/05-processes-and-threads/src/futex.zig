//! A mutex built from one 32-bit word and the futex system call: what std.Io.Mutex does underneath, in 25 lines.
//! The word is 0 (unlocked), 1 (locked, nobody waiting) or 2 (locked, somebody may be asleep in the kernel).
//! The fast path never enters the kernel; only contention does.
const std = @import("std");
const linux = std.os.linux;

pub const Mutex = struct {
    state: std.atomic.Value(u32) = .init(0),

    pub fn lock(m: *Mutex) void {
        if (m.state.cmpxchgStrong(0, 1, .acquire, .monotonic) == null) return; // got it without the kernel
        // slow path: say "locked with waiters" (2) and sleep until the word changes; whoever gets 0 back owns the lock
        while (m.state.swap(2, .acquire) != 0) wait(&m.state.raw, 2);
    }

    pub fn unlock(m: *Mutex) void {
        if (m.state.swap(0, .release) == 2) wake(&m.state.raw, 1); // wake one sleeper, if there may be any
    }
};

/// A condition variable on the same idea: a counter that changes on every signal.
pub const Condition = struct {
    seq: std.atomic.Value(u32) = .init(0),

    /// Release `m`, sleep until signalled, take `m` again. Callers re-check their condition in a loop (spurious wake-ups happen).
    pub fn wait(c: *Condition, m: *Mutex) void {
        const seen = c.seq.load(.monotonic);
        m.unlock();
        waitOn(&c.seq.raw, seen);
        m.lock();
    }

    pub fn signal(c: *Condition) void {
        _ = c.seq.fetchAdd(1, .release);
        wake(&c.seq.raw, 1);
    }

    pub fn broadcast(c: *Condition) void {
        _ = c.seq.fetchAdd(1, .release);
        wake(&c.seq.raw, std.math.maxInt(i32));
    }
};

fn wait(ptr: *const u32, expected: u32) void {
    waitOn(ptr, expected);
}

/// Sleep only if *ptr still equals `expected` (the kernel checks that atomically: this is what makes futexes race-free).
fn waitOn(ptr: *const u32, expected: u32) void {
    _ = linux.futex_4arg(ptr, .{ .cmd = .WAIT, .private = true }, expected, null);
}

fn wake(ptr: *const u32, n: u32) void {
    _ = linux.futex_3arg(ptr, .{ .cmd = .WAKE, .private = true }, n);
}

const Shared = struct {
    mutex: Mutex = .{},
    counter: u64 = 0,
};

fn bump(sh: *Shared, times: usize) void {
    for (0..times) |_| {
        sh.mutex.lock();
        sh.counter += 1;
        sh.mutex.unlock();
    }
}

test "four threads, one mutex, no lost updates" {
    var sh: Shared = .{};
    var threads: [4]std.Thread = undefined;
    for (&threads) |*t| t.* = try std.Thread.spawn(.{}, bump, .{ &sh, 50_000 });
    for (threads) |t| t.join();
    try std.testing.expectEqual(@as(u64, 200_000), sh.counter);
}
