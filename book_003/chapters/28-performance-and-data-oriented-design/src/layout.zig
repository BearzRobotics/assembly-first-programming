//! Lab 2: the same data in three layouts. Array of structs, struct of arrays (by hand and with std.MultiArrayList),
//! and a hot/cold split. The facts that do not depend on the machine (sizes, bytes streamed, cache lines touched)
//! are printed as numbers; the times are one run and only ratios are used in conclusions.
const std = @import("std");
const bench = @import("bench.zig");
const Writer = std.Io.Writer;

/// One particle, 64 bytes: exactly one cache line on the machines this book was written on (64-byte lines).
pub const Particle = struct {
    x: f32,
    y: f32,
    z: f32,
    vx: f32,
    vy: f32,
    vz: f32,
    mass: f32,
    id: u32,
    flags: u32,
    generation: u32,
    name: [24]u8,
};

/// The six fields the update loop touches.
pub const Hot = struct { x: f32, y: f32, z: f32, vx: f32, vy: f32, vz: f32 };

pub const cache_line = 64;

comptime {
    std.debug.assert(@sizeOf(Particle) == 64);
    std.debug.assert(@sizeOf(Hot) == 24);
}

const Aos = struct { items: []Particle };
const Soa = struct { x: []f32, y: []f32, z: []f32, vx: []f32, vy: []f32, vz: []f32 };
const HotOnly = struct { items: []Hot };

fn sumXAos(a: Aos) void {
    var s: f32 = 0;
    for (a.items) |p| s += p.x;
    std.mem.doNotOptimizeAway(s);
}

fn sumXSoa(a: Soa) void {
    var s: f32 = 0;
    for (a.x) |v| s += v;
    std.mem.doNotOptimizeAway(s);
}

fn sumXMal(m: std.MultiArrayList(Particle)) void {
    var s: f32 = 0;
    for (m.items(.x)) |v| s += v;
    std.mem.doNotOptimizeAway(s);
}

fn stepAos(a: Aos) void {
    for (a.items) |*p| {
        p.x += p.vx * 0.01;
        p.y += p.vy * 0.01;
        p.z += p.vz * 0.01;
    }
}

fn stepSoa(a: Soa) void {
    for (a.x, a.vx) |*p, v| p.* += v * 0.01;
    for (a.y, a.vy) |*p, v| p.* += v * 0.01;
    for (a.z, a.vz) |*p, v| p.* += v * 0.01;
}

fn stepHot(a: HotOnly) void {
    for (a.items) |*p| {
        p.x += p.vx * 0.01;
        p.y += p.vy * 0.01;
        p.z += p.vz * 0.01;
    }
}

fn linesTouched(n: usize, bytes_per_element: usize) usize {
    return (n * bytes_per_element + cache_line - 1) / cache_line;
}

pub fn run(w: *Writer, alloc: std.mem.Allocator, args: []const []const u8) !void {
    const n: usize = if (args.len > 0) try std.fmt.parseInt(usize, args[0], 10) else 2_000_000;

    var aos: Aos = .{ .items = try alloc.alloc(Particle, n) };
    defer alloc.free(aos.items);
    var soa: Soa = .{
        .x = try alloc.alloc(f32, n),
        .y = try alloc.alloc(f32, n),
        .z = try alloc.alloc(f32, n),
        .vx = try alloc.alloc(f32, n),
        .vy = try alloc.alloc(f32, n),
        .vz = try alloc.alloc(f32, n),
    };
    defer inline for (.{ soa.x, soa.y, soa.z, soa.vx, soa.vy, soa.vz }) |s| alloc.free(s);
    var hot: HotOnly = .{ .items = try alloc.alloc(Hot, n) };
    defer alloc.free(hot.items);
    var mal: std.MultiArrayList(Particle) = .empty;
    defer mal.deinit(alloc);
    try mal.ensureTotalCapacity(alloc, n);

    for (0..n) |i| {
        const f: f32 = @floatFromInt(i % 1000);
        const p: Particle = .{ .x = f, .y = f + 1, .z = f + 2, .vx = 1, .vy = 2, .vz = 3, .mass = 1, .id = @intCast(i), .flags = 0, .generation = 0, .name = @splat('p') };
        aos.items[i] = p;
        soa.x[i] = p.x;
        soa.y[i] = p.y;
        soa.z[i] = p.z;
        soa.vx[i] = p.vx;
        soa.vy[i] = p.vy;
        soa.vz[i] = p.vz;
        hot.items[i] = .{ .x = p.x, .y = p.y, .z = p.z, .vx = p.vx, .vy = p.vy, .vz = p.vz };
        mal.appendAssumeCapacity(p);
    }

    try w.print("n = {d} particles\n", .{n});
    try w.print("@sizeOf(Particle) = {d} bytes, @sizeOf(Hot) = {d} bytes, MultiArrayList bytes per element = {d}\n", .{ @sizeOf(Particle), @sizeOf(Hot), @sizeOf(f32) });
    try w.print("summing one f32 field: array of structs streams {d} bytes = {d} cache lines; struct of arrays streams {d} bytes = {d} cache lines\n", .{ n * @sizeOf(Particle), linesTouched(n, @sizeOf(Particle)), n * 4, linesTouched(n, 4) });
    try w.print("updating position from velocity: AoS streams {d} bytes, hot/cold split {d} bytes, struct of arrays {d} bytes (6 streams)\n", .{ n * @sizeOf(Particle), n * @sizeOf(Hot), n * 24 });

    const reps = 7;
    const a = bench.measure(reps, aos, sumXAos);
    const s = bench.measure(reps, soa, sumXSoa);
    const m = bench.measure(reps, mal, sumXMal);
    try w.print("sum of x:      AoS {d} us, SoA {d} us, MultiArrayList {d} us (min of {d}, one run)\n", .{ a.min / 1000, s.min / 1000, m.min / 1000, reps });
    try w.print("sum of x: SoA is at least 1.5x faster than AoS: {}\n", .{bench.ratio(a, s) >= 1.5});
    try w.print("sum of x: MultiArrayList within 2x of the hand-written SoA: {}\n", .{bench.ratio(m, s) <= 2.0 and bench.ratio(s, m) <= 2.0});

    const ua = bench.measure(reps, aos, stepAos);
    const uh = bench.measure(reps, hot, stepHot);
    const us = bench.measure(reps, soa, stepSoa);
    try w.print("position update: AoS {d} us, hot/cold {d} us, SoA {d} us (min of {d}, one run)\n", .{ ua.min / 1000, uh.min / 1000, us.min / 1000, reps });
    try w.print("position update: the hot/cold split is at least 1.5x faster than AoS: {}\n", .{bench.ratio(ua, uh) >= 1.5});
}

test "layouts have the sizes the chapter claims" {
    try std.testing.expectEqual(@as(usize, 64), @sizeOf(Particle));
    try std.testing.expectEqual(@as(usize, 24), @sizeOf(Hot));
    try std.testing.expectEqual(@as(usize, 1_000_000), linesTouched(1_000_000, 64));
    try std.testing.expectEqual(@as(usize, 62_500), linesTouched(1_000_000, 4));
}
