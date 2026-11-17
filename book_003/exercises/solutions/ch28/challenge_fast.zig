//! Challenge solution: the same output, without the per-word allocation (a word that is already in the table needs no
//! copy) and without the linear search (a hash table). The table's memory is sized once, up front.
const std = @import("std");

const Entry = struct { word: []const u8, count: u32 };

pub fn main(init: std.process.Init) !void {
    const alloc = init.gpa;
    var it = init.minimal.args.iterate();
    _ = it.next();
    const path = it.next().?;
    const text = try std.Io.Dir.cwd().readFileAlloc(init.io, path, alloc, .limited(1 << 28));
    defer alloc.free(text);

    // the words are slices of `text`, which stays alive: no copies at all
    var map: std.StringHashMapUnmanaged(u32) = .empty;
    defer map.deinit(alloc);
    try map.ensureTotalCapacity(alloc, 4096);
    var words = std.mem.tokenizeAny(u8, text, " \n");
    while (words.next()) |word| {
        const gop = try map.getOrPut(alloc, word);
        if (gop.found_existing) gop.value_ptr.* += 1 else gop.value_ptr.* = 1;
    }
    var entries: std.ArrayList(Entry) = .empty;
    defer entries.deinit(alloc);
    try entries.ensureTotalCapacity(alloc, map.count());
    var mit = map.iterator();
    while (mit.next()) |kv| entries.appendAssumeCapacity(.{ .word = kv.key_ptr.*, .count = kv.value_ptr.* });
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
