// Chapter 17: Zig's hash maps. std.StringHashMap is an open-addressing table with a fixed, repeatable hash (iteration order is the same
// on every run, and it is NOT insertion order). std.StringArrayHashMap is the data-oriented one: it keeps keys and values in arrays in
// insertion order (a structure of arrays) and a separate index of positions, exactly the "table is only an index" design of this chapter.
const std = @import("std");

pub fn main() !void {
    const alloc = std.heap.page_allocator;
    const keys = [_][]const u8{ "pear", "apple", "plum", "fig", "cherry", "kiwi", "lime", "date", "mango", "olive" };

    var plain: std.StringHashMapUnmanaged(usize) = .empty;
    defer plain.deinit(alloc);
    var ordered: std.StringArrayHashMapUnmanaged(usize) = .empty;
    defer ordered.deinit(alloc);
    for (keys) |k| {
        try plain.put(alloc, k, k.len);
        try ordered.put(alloc, k, k.len);
    }
    std.debug.print("Zig: StringHashMap iteration order:      ", .{});
    var it = plain.iterator();
    while (it.next()) |e| std.debug.print("{s} ", .{e.key_ptr.*});
    std.debug.print("\n", .{});
    std.debug.print("Zig: StringArrayHashMap iteration order: ", .{});
    for (ordered.keys()) |k| std.debug.print("{s} ", .{k});
    std.debug.print("(insertion order)\n", .{});

    // swapRemove: the last key moves into the hole, and the map fixes its own index; orderedRemove slides everything down.
    _ = ordered.swapRemove("pear");
    std.debug.print("Zig: after swapRemove(\"pear\"):          ", .{});
    for (ordered.keys()) |k| std.debug.print("{s} ", .{k});
    std.debug.print("(olive took pear's place)\n", .{});
    _ = ordered.orderedRemove("apple");
    std.debug.print("Zig: after orderedRemove(\"apple\"):      ", .{});
    for (ordered.keys()) |k| std.debug.print("{s} ", .{k});
    std.debug.print("(everything after it moved down, and every stored position after it was rewritten)\n", .{});

    std.debug.print("Zig: std.hash.Fnv1a_32.hash(\"foobar\") = 0x{x:0>8}\n", .{std.hash.Fnv1a_32.hash("foobar")});
    std.debug.print("Zig: the maximum load factor of std.HashMap is {d}%; Chapter 17's table uses 75%\n", .{std.hash_map.default_max_load_percentage});
}
