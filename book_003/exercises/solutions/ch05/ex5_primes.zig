//! Exercise 5: count the primes below 100000 with the chapter's thread pool: eight tasks, each owns a range.
const std = @import("std");
const lib = @import("lib");

const Range = struct { lo: u32, hi: u32, count: u32 = 0 };

fn countPrimes(ctx: *anyopaque) void {
    const r: *Range = @ptrCast(@alignCast(ctx));
    var n = r.lo;
    while (n < r.hi) : (n += 1) {
        if (n < 2) continue;
        var d: u32 = 2;
        const is_prime = while (d * d <= n) : (d += 1) {
            if (n % d == 0) break false;
        } else true;
        if (is_prime) r.count += 1;
    }
}

pub fn main(init: std.process.Init) !void {
    var obuf: [1024]u8 = undefined;
    var ow = std.Io.File.stdout().writer(init.io, &obuf);
    const out = &ow.interface;
    defer out.flush() catch {};
    const p = try lib.pool.Pool.init(init.gpa, 4, 8);
    defer p.deinit();
    var ranges: [8]Range = undefined;
    for (&ranges, 0..) |*r, i| {
        r.* = .{ .lo = @intCast(i * 12500), .hi = @intCast((i + 1) * 12500) };
        p.submit(countPrimes, r);
    }
    p.wait();
    var total: u32 = 0;
    for (ranges) |r| total += r.count;
    try out.print("primes below 100000: {d}\n", .{total});
}
