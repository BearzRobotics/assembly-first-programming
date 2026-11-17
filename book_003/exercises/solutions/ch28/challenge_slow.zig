//! Challenge baseline: count word frequencies in a text file and print the five most frequent words.
//! It is correct and slow on purpose: one allocation per word and a linear search through the words seen so far.
const std = @import("std");

const Entry = struct { word: []u8, count: u32 };

pub fn main(init: std.process.Init) !void {
    const alloc = init.gpa;
    var it = init.minimal.args.iterate();
    _ = it.next();
    const path = it.next().?;
    const text = try std.Io.Dir.cwd().readFileAlloc(init.io, path, alloc, .limited(1 << 28));
    defer alloc.free(text);

    var entries: std.ArrayList(Entry) = .empty;
    var words = std.mem.tokenizeAny(u8, text, " \n");
    while (words.next()) |raw| {
        const word = try alloc.dupe(u8, raw);
        var found = false;
        for (entries.items) |*e| {
            if (std.mem.eql(u8, e.word, word)) {
                e.count += 1;
                found = true;
                break;
            }
        }
        if (found) alloc.free(word) else try entries.append(alloc, .{ .word = word, .count = 1 });
    }
    std.mem.sort(Entry, entries.items, {}, struct {
        fn gt(_: void, a: Entry, b: Entry) bool {
            if (a.count != b.count) return a.count > b.count;
            return std.mem.lessThan(u8, a.word, b.word);
        }
    }.gt);
    var buf: [1024]u8 = undefined;
    var ow = std.Io.File.stdout().writer(init.io, &buf);
    const w = &ow.interface;
    try w.print("{d} distinct words\n", .{entries.items.len});
    for (entries.items[0..@min(5, entries.items.len)]) |e| try w.print("{s} {d}\n", .{ e.word, e.count });
    try w.flush();
}
