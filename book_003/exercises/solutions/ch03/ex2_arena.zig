// Exercise 2: 1000 small strings, one arena, one free. The arena sits on a DebugAllocator, which proves nothing leaks.
const std = @import("std");
const pr = @import("pr.zig");

pub fn main() !void {
    var dbg: std.heap.DebugAllocator(.{}) = .init;
    var arena: std.heap.ArenaAllocator = .init(dbg.allocator());
    const a = arena.allocator();
    var total: usize = 0;
    for (0..1000) |i| {
        const s = try std.fmt.allocPrint(a, "string number {d}", .{i}); // never freed one by one
        total += s.len;
    }
    arena.deinit(); // everything goes at once
    pr.print("1000 strings, {d} bytes of text, leaks: {s}\n", .{ total, @tagName(dbg.deinit()) });
}
