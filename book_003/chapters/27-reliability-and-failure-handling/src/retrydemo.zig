//! retrydemo: the delay schedule of exponential backoff, with and without jitter (section 27.6).
const std = @import("std");
const lib = @import("lib");
const retry = lib.retry;
const Writer = std.Io.Writer;

fn row(w: *Writer, label: []const u8, p: retry.Policy, seed: u64) !void {
    var prng = std.Random.DefaultPrng.init(seed);
    try w.print("{s:<14}", .{label});
    for (1..9) |a| try w.print(" {d:>4}", .{retry.delay(p, @intCast(a), prng.random()) / 1_000_000});
    try w.writeAll("  (ms, retries 1..8)\n");
}

const Service = struct {
    fail_first: u32,
    calls: u32 = 0,
    fn op(self: *Service) anyerror!void {
        self.calls += 1;
        if (self.calls <= self.fail_first) return error.ConnectionRefused;
    }
};

pub fn main(init: std.process.Init) !void {
    var buf: [2048]u8 = undefined;
    var ow = std.Io.File.stdout().writer(init.io, &buf);
    const w = &ow.interface;
    const base: retry.Policy = .{ .base_ns = 10_000_000, .cap_ns = 1_000_000_000, .max_attempts = 8 };
    try row(w, "no jitter", .{ .base_ns = base.base_ns, .cap_ns = base.cap_ns, .jitter = .none }, 1);
    try row(w, "full, seed 1", base, 1);
    try row(w, "full, seed 2", base, 2);
    try row(w, "full, seed 3", base, 3);

    var prng = std.Random.DefaultPrng.init(1);
    var fake: retry.FakeSleeper = .{};
    var svc: Service = .{ .fail_first = 3 };
    const out1 = retry.run(.{ .jitter = .none, .max_attempts = 5 }, prng.random(), &fake, &svc, Service.op);
    try w.print("service up on the 4th try: {d} attempts, success: {}, would have slept {d} ms\n", .{ out1.attempts, out1.result == null, fake.total_ns / 1_000_000 });
    var fake2: retry.FakeSleeper = .{};
    var dead: Service = .{ .fail_first = 1000 };
    const out2 = retry.run(.{ .jitter = .none, .max_attempts = 5 }, prng.random(), &fake2, &dead, Service.op);
    try w.print("service never up: {d} attempts, then error.{s}; would have slept {d} ms\n", .{ out2.attempts, @errorName(out2.result.?), fake2.total_ns / 1_000_000 });
    var gone: Service = .{ .fail_first = 1 };
    const Denied = struct {
        fn op(s: *Service) anyerror!void {
            s.calls += 1;
            return error.AccessDenied;
        }
    };
    const out3 = retry.run(.{ .jitter = .none }, prng.random(), &fake2, &gone, Denied.op);
    try w.print("permission denied: {d} attempt, error.{s} (permanent errors are not retried)\n", .{ out3.attempts, @errorName(out3.result.?) });
    try w.flush();
}
