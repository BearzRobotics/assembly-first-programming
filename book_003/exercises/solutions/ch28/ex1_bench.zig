//! Exercise 1: benchmark std.mem.sort on 200,000 random u32, honestly: warm up, repeat, report min/median/max, subtract
//! the cost of the copy that restores the unsorted input, and prove the result was used.
const std = @import("std");
const bench = @import("bench");

const Job = struct { src: []const u32, dst: []u32, sort: bool };

fn job(j: Job) void {
    @memcpy(j.dst, j.src);
    if (j.sort) std.mem.sort(u32, j.dst, {}, std.sort.asc(u32));
    std.mem.doNotOptimizeAway(j.dst.ptr);
}

pub fn main(init: std.process.Init) !void {
    var buf: [2048]u8 = undefined;
    var ow = std.Io.File.stdout().writer(init.io, &buf);
    const w = &ow.interface;
    const alloc = init.gpa;
    const n = 200_000;
    const src = try alloc.alloc(u32, n);
    defer alloc.free(src);
    const dst = try alloc.alloc(u32, n);
    defer alloc.free(dst);
    var prng = std.Random.DefaultPrng.init(2024);
    for (src) |*v| v.* = prng.random().int(u32);

    const copy = bench.measure(15, Job{ .src = src, .dst = dst, .sort = false }, job);
    const both = bench.measure(15, Job{ .src = src, .dst = dst, .sort = true }, job);
    try w.print("copy only:     min {d} us, median {d} us, max {d} us\n", .{ copy.min / 1000, copy.median / 1000, copy.max / 1000 });
    try w.print("copy and sort: min {d} us, median {d} us, max {d} us\n", .{ both.min / 1000, both.median / 1000, both.max / 1000 });
    try w.print("sort alone (difference of the minimums): about {d} us\n", .{(both.min -| copy.min) / 1000});
    try w.print("the output is sorted: {}\n", .{std.sort.isSorted(u32, dst, {}, std.sort.asc(u32))});
    try w.print("sorting costs more than copying: {}\n", .{both.min > copy.min});
    try w.print("min <= median <= max for both: {}\n", .{copy.min <= copy.median and copy.median <= copy.max and both.min <= both.median and both.median <= both.max});
    try w.flush();
}
