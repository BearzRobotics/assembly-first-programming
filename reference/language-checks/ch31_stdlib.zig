// Chapter 31: the data structures of Chapters 15 to 20, as Zig 0.17 gives them. One line per structure, each really used.
const std = @import("std");
const Item = struct { xp: u32, level: u8 };
fn lessThan(_: void, a: u32, b: u32) std.math.Order {
    return std.math.order(a, b);
}
pub fn main() !void {
    var gpa: std.heap.DebugAllocator(.{}) = .init;
    defer _ = gpa.deinit();
    const alloc = gpa.allocator();
    // Chapter 15: the dynamic array (std.ArrayList is "unmanaged": the allocator is passed to each call)
    var list: std.ArrayList(u32) = .empty;
    defer list.deinit(alloc);
    for ([_]u32{ 30, 10, 20 }) |v| try list.append(alloc, v);
    std.debug.print("Zig ArrayList: len {d}, last {d}\n", .{ list.items.len, list.items[list.items.len - 1] });
    // Chapter 16: structure of arrays
    var soa: std.MultiArrayList(Item) = .{};
    defer soa.deinit(alloc);
    try soa.append(alloc, .{ .xp = 100, .level = 1 });
    try soa.append(alloc, .{ .xp = 250, .level = 2 });
    soa.swapRemove(0);
    std.debug.print("Zig MultiArrayList: after swapRemove(0) the xp column is {any}\n", .{soa.items(.xp)});
    // Chapter 17: hash map
    var map: std.StringHashMapUnmanaged(u32) = .empty;
    defer map.deinit(alloc);
    try map.put(alloc, "isolde", 2);
    std.debug.print("Zig StringHashMap: isolde -> {d}, missing -> {any}\n", .{ map.get("isolde").?, map.get("pip") });
    // Chapter 18: binary heap
    var pq: std.PriorityQueue(u32, void, lessThan) = .initContext({});
    defer pq.deinit(alloc);
    for ([_]u32{ 30, 10, 20 }) |v| try pq.push(alloc, v);
    std.debug.print("Zig PriorityQueue: pops {d} first\n", .{pq.pop().?});
    // Chapter 19: arena
    var arena = std.heap.ArenaAllocator.init(alloc);
    const a = try arena.allocator().alloc(u8, 100);
    _ = a;
    arena.deinit();
    std.debug.print("Zig ArenaAllocator: 100 bytes allocated, all freed by one deinit\n", .{});
    // Chapter 20: sorting and bitsets
    var xs = [_]u32{ 30, 10, 20 };
    std.sort.pdq(u32, &xs, {}, std.sort.asc(u32));
    var bits = try std.bit_set.DynamicBitSet.initEmpty(alloc, 70);
    defer bits.deinit();
    bits.set(65);
    std.debug.print("Zig sort.pdq: {any}; DynamicBitSet: bit 65 is {any}, count {d}\n", .{ xs, bits.isSet(65), bits.count() });
}
