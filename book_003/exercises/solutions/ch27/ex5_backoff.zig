//! Exercise 5: "equal jitter": half of the ceiling is fixed, the other half is random. Check the bounds on 1000 draws
//! per attempt and print the fixed schedule for base 50 ms, cap 400 ms.
const std = @import("std");

fn equalJitter(base_ms: u64, cap_ms: u64, attempt: u32, rng: std.Random) u64 {
    const ceiling = @min(cap_ms, base_ms << @intCast(@min(attempt - 1, 20)));
    return ceiling / 2 + rng.uintAtMost(u64, ceiling - ceiling / 2);
}

pub fn main(init: std.process.Init) !void {
    var buf: [1024]u8 = undefined;
    var ow = std.Io.File.stdout().writer(init.io, &buf);
    const w = &ow.interface;
    var prng = std.Random.DefaultPrng.init(5);
    for (1..8) |a| {
        const ceiling = @min(@as(u64, 400), @as(u64, 50) << @intCast(a - 1));
        var lo: u64 = std.math.maxInt(u64);
        var hi: u64 = 0;
        for (0..1000) |_| {
            const d = equalJitter(50, 400, @intCast(a), prng.random());
            lo = @min(lo, d);
            hi = @max(hi, d);
        }
        const ok = lo >= ceiling / 2 and hi <= ceiling;
        try w.print("retry {d}: ceiling {d} ms, 1000 draws between {d} and {d}: within [ceiling/2, ceiling]: {}\n", .{ a, ceiling, lo, hi, ok });
    }
    try w.flush();
}
