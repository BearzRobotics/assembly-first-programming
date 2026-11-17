//! Exercise 3: hot/cold splitting. An entity has 16 bytes that the inner loop reads and 240 bytes that it never does.
const std = @import("std");
const bench = @import("bench");

const Entity = struct { x: f32, y: f32, vx: f32, vy: f32, cold: [240]u8 };
const Hot = struct { x: f32, y: f32, vx: f32, vy: f32 };
const n = 500_000;

fn stepWhole(e: []Entity) void {
    for (e) |*p| {
        p.x += p.vx;
        p.y += p.vy;
    }
    std.mem.doNotOptimizeAway(e.ptr);
}
fn stepHot(h: []Hot) void {
    for (h) |*p| {
        p.x += p.vx;
        p.y += p.vy;
    }
    std.mem.doNotOptimizeAway(h.ptr);
}

pub fn main(init: std.process.Init) !void {
    var buf: [2048]u8 = undefined;
    var ow = std.Io.File.stdout().writer(init.io, &buf);
    const w = &ow.interface;
    const alloc = init.gpa;
    const e = try alloc.alloc(Entity, n);
    defer alloc.free(e);
    const h = try alloc.alloc(Hot, n);
    defer alloc.free(h);
    for (e, h) |*a, *b| {
        a.* = .{ .x = 0, .y = 0, .vx = 1, .vy = 2, .cold = @splat(0) };
        b.* = .{ .x = 0, .y = 0, .vx = 1, .vy = 2 };
    }
    try w.print("@sizeOf(Entity) = {d}, @sizeOf(Hot) = {d}\n", .{ @sizeOf(Entity), @sizeOf(Hot) });
    try w.print("one step reads {d} bytes with the whole struct and {d} bytes with the split ({d}x fewer)\n", .{ n * @sizeOf(Entity), n * @sizeOf(Hot), @sizeOf(Entity) / @sizeOf(Hot) });
    const a = bench.measure(9, e, stepWhole);
    const b = bench.measure(9, h, stepHot);
    try w.print("the split version is at least 2x faster: {}\n", .{bench.ratio(a, b) >= 2});
    try w.flush();
}
