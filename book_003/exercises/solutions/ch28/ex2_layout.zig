//! Exercise 2: the same records as an array of structs and as a struct of arrays. Sum field `a` of 4,000,000 records.
const std = @import("std");
const bench = @import("bench");

const Record = struct { id: u64, a: f64, b: f64, c: f64, tag: [16]u8 };
const n = 4_000_000;

const Aos = []const Record;
const Soa = struct { id: []const u64, a: []const f64, b: []const f64, c: []const f64 };

fn sumAos(r: Aos) void {
    var s: f64 = 0;
    for (r) |x| s += x.a;
    std.mem.doNotOptimizeAway(s);
}
fn sumSoa(r: Soa) void {
    var s: f64 = 0;
    for (r.a) |x| s += x;
    std.mem.doNotOptimizeAway(s);
}

pub fn main(init: std.process.Init) !void {
    var buf: [2048]u8 = undefined;
    var ow = std.Io.File.stdout().writer(init.io, &buf);
    const w = &ow.interface;
    const alloc = init.gpa;
    const recs = try alloc.alloc(Record, n);
    defer alloc.free(recs);
    const id = try alloc.alloc(u64, n);
    defer alloc.free(id);
    const a = try alloc.alloc(f64, n);
    defer alloc.free(a);
    const b = try alloc.alloc(f64, n);
    defer alloc.free(b);
    const c = try alloc.alloc(f64, n);
    defer alloc.free(c);
    for (0..n) |i| {
        const f: f64 = @floatFromInt(i % 100);
        recs[i] = .{ .id = i, .a = f, .b = f, .c = f, .tag = @splat(0) };
        id[i] = i;
        a[i] = f;
        b[i] = f;
        c[i] = f;
    }
    try w.print("@sizeOf(Record) = {d}\n", .{@sizeOf(Record)});
    try w.print("summing a: AoS streams {d} bytes = {d} cache lines; SoA streams {d} bytes = {d} cache lines\n", .{ n * @sizeOf(Record), n * @sizeOf(Record) / 64, n * 8, n * 8 / 64 });
    const t_aos = bench.measure(9, @as(Aos, recs), sumAos);
    const t_soa = bench.measure(9, Soa{ .id = id, .a = a, .b = b, .c = c }, sumSoa);
    try w.print("SoA is at least 1.5x faster than AoS: {}\n", .{bench.ratio(t_aos, t_soa) >= 1.5});
    try w.flush();
}
