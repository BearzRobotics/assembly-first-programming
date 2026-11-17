// 3.10: a short tour of std: a hash map, a sort, parsing and splitting. Count the words of a fixed text; print them sorted.
const std = @import("std");
const pr = @import("pr.zig");

pub fn main(init: std.process.Init) !void {
    const gpa = init.gpa;
    const text = "the quick brown fox jumps over the lazy dog the end";
    var counts: std.StringHashMap(u32) = .init(gpa);
    defer counts.deinit();
    var words = std.mem.tokenizeScalar(u8, text, ' ');
    while (words.next()) |w| {
        const e = try counts.getOrPut(w);
        if (!e.found_existing) e.value_ptr.* = 0;
        e.value_ptr.* += 1;
    }
    var keys: std.ArrayList([]const u8) = .empty;
    defer keys.deinit(gpa);
    var kit = counts.keyIterator();
    while (kit.next()) |k| try keys.append(gpa, k.*);
    std.mem.sort([]const u8, keys.items, {}, struct {
        fn less(_: void, a: []const u8, b: []const u8) bool {
            return std.mem.lessThan(u8, a, b);
        }
    }.less);
    for (keys.items) |k| pr.print("{s:<6} {d}\n", .{ k, counts.get(k).? });
    pr.print("{d} distinct words\n", .{counts.count()});
}
