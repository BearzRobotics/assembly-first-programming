//! Retrying with exponential backoff, written so that a test can run it without sleeping: time is a parameter.
const std = @import("std");
const sys = @import("sys.zig");

pub const Jitter = enum { none, full };

pub const Policy = struct {
    base_ns: u64 = 10_000_000, // delay before the second attempt
    cap_ns: u64 = 1_000_000_000, // no delay is ever longer than this
    max_attempts: u32 = 5, // total attempts, the first one included
    jitter: Jitter = .full,
};

/// Is it worth trying again? A transient failure may go away by itself; a permanent one will not.
pub fn isTransient(err: anyerror) bool {
    return switch (err) {
        error.Interrupted, error.WouldBlock, error.TimedOut, error.ConnectionRefused, error.NoSpace => true,
        else => false,
    };
}

/// The wait before attempt number `attempt` (1 = the first retry): base * 2^(attempt-1), capped; with full jitter
/// a uniformly random value between 0 and that (the "full jitter" scheme: it spreads out clients that failed together).
pub fn delay(p: Policy, attempt: u32, rng: std.Random) u64 {
    const shift: u6 = @intCast(@min(attempt - 1, 40));
    const ceiling = @min(p.cap_ns, std.math.mul(u64, p.base_ns, @as(u64, 1) << shift) catch p.cap_ns);
    return switch (p.jitter) {
        .none => ceiling,
        .full => rng.uintAtMost(u64, ceiling),
    };
}

/// A clock for tests: sleeping adds to a total and writes the delay to a log; nothing really waits.
pub const FakeSleeper = struct {
    total_ns: u64 = 0,
    delays: [32]u64 = undefined,
    count: usize = 0,

    pub fn sleep(self: *FakeSleeper, ns: u64) void {
        if (self.count < self.delays.len) self.delays[self.count] = ns;
        self.count += 1;
        self.total_ns += ns;
    }
};

/// The real clock.
pub const RealSleeper = struct {
    pub fn sleep(_: *RealSleeper, ns: u64) void {
        sys.sleepNs(ns);
    }
};

pub const Outcome = struct { attempts: u32, result: ?anyerror };

/// Call `op(ctx)` until it succeeds, fails with a permanent error, or `max_attempts` is used up.
/// Returns how many attempts were made and the last error (null when it succeeded).
pub fn run(p: Policy, rng: std.Random, sleeper: anytype, ctx: anytype, comptime op: anytype) Outcome {
    var attempt: u32 = 1;
    while (true) : (attempt += 1) {
        if (op(ctx)) |_| {
            return .{ .attempts = attempt, .result = null };
        } else |err| {
            if (!isTransient(err) or attempt >= p.max_attempts) return .{ .attempts = attempt, .result = err };
        }
        sleeper.sleep(delay(p, attempt, rng));
    }
}

test "without jitter the delays double up to the cap" {
    var prng = std.Random.DefaultPrng.init(1);
    const p: Policy = .{ .base_ns = 10, .cap_ns = 100, .jitter = .none };
    const want = [_]u64{ 10, 20, 40, 80, 100, 100 };
    for (want, 1..) |w, a| try std.testing.expectEqual(w, delay(p, @intCast(a), prng.random()));
}

test "full jitter stays between zero and the ceiling" {
    var prng = std.Random.DefaultPrng.init(7);
    const p: Policy = .{ .base_ns = 10, .cap_ns = 100, .jitter = .full };
    for (1..60) |a| {
        const d = delay(p, @intCast(a), prng.random());
        try std.testing.expect(d <= 100);
    }
}

const Flaky = struct {
    fail_first: u32,
    calls: u32 = 0,
    err: anyerror = error.WouldBlock,
    fn op(self: *Flaky) anyerror!void {
        self.calls += 1;
        if (self.calls <= self.fail_first) return self.err;
    }
};

test "run retries transient errors and stops at the first success" {
    var prng = std.Random.DefaultPrng.init(1);
    var sl: FakeSleeper = .{};
    var f: Flaky = .{ .fail_first = 3 };
    const out = run(.{ .jitter = .none, .base_ns = 5 }, prng.random(), &sl, &f, Flaky.op);
    try std.testing.expectEqual(@as(u32, 4), out.attempts);
    try std.testing.expect(out.result == null);
    try std.testing.expectEqual(@as(u64, 5 + 10 + 20), sl.total_ns);
}

test "run gives up after max_attempts and never retries a permanent error" {
    var prng = std.Random.DefaultPrng.init(1);
    var sl: FakeSleeper = .{};
    var f: Flaky = .{ .fail_first = 100 };
    var out = run(.{ .jitter = .none, .max_attempts = 4 }, prng.random(), &sl, &f, Flaky.op);
    try std.testing.expectEqual(@as(u32, 4), out.attempts);
    try std.testing.expect(out.result.? == error.WouldBlock);
    var g: Flaky = .{ .fail_first = 100, .err = error.AccessDenied };
    out = run(.{ .jitter = .none }, prng.random(), &sl, &g, Flaky.op);
    try std.testing.expectEqual(@as(u32, 1), out.attempts);
}
