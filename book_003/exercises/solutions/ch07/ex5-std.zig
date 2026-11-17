// Exercise 5: the chapter's torture test against the standard library's allocators.
const std = @import("std");
const alloclib = @import("alloclib");

fn go(w: *std.Io.Writer, name: []const u8, a: std.mem.Allocator) !void {
    const r = try alloclib.torture.run(a, .{ .seed = 5, .steps = 10000 });
    try w.print("{s}: ok, {d} allocs, {d} frees, {d} resize calls\n", .{ name, r.allocs, r.frees, r.resizes });
}

pub fn main(init: std.process.Init) !void {
    var buf: [1024]u8 = undefined;
    var fw = std.Io.File.stdout().writer(init.io, &buf);
    const w = &fw.interface;
    defer w.flush() catch {};
    try go(w, "page_allocator", std.heap.page_allocator);
    try go(w, "smp_allocator", std.heap.smp_allocator);
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    try go(w, "ArenaAllocator", arena.allocator());
    var dbg: std.heap.DebugAllocator(.{}) = .init;
    try go(w, "DebugAllocator", dbg.allocator());
    try w.print("DebugAllocator leak check: {s}\n", .{@tagName(dbg.deinit())});
}
