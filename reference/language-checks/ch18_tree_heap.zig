// Chapter 18 in Zig 0.17: std.PriorityQueue is a binary heap; std.Treap is a binary search tree that stays balanced by giving
// every node a RANDOM priority (the heap rule and the search-tree rule on the same nodes).
const std = @import("std");

fn lessThan(_: void, a: u32, b: u32) std.math.Order {
    return std.math.order(a, b);
}
const Treap = std.Treap(u32, std.math.order);

fn height(n: ?*Treap.Node) usize {
    const node = n orelse return 0;
    return 1 + @max(height(node.children[0]), height(node.children[1]));
}

pub fn main() !void {
    var gpa: std.heap.DebugAllocator(.{}) = .init;
    defer _ = gpa.deinit();
    const alloc = gpa.allocator();

    var pq: std.PriorityQueue(u32, void, lessThan) = .initContext({});
    defer pq.deinit(alloc);
    try pq.pushSlice(alloc, &.{ 9, 4, 7, 1, 8, 2, 6, 3, 5 });
    std.debug.print("Zig std.PriorityQueue pops:", .{});
    while (pq.pop()) |v| std.debug.print(" {}", .{v});
    std.debug.print("\n", .{});

    var treap: Treap = .{};
    const nodes = try alloc.alloc(Treap.Node, 1023);
    defer alloc.free(nodes);
    var k: u32 = 1;
    while (k <= 1023) : (k += 1) {
        var entry = treap.getEntryFor(k);
        entry.set(&nodes[k - 1]);
    }
    const h = height(treap.root);
    std.debug.print("Zig std.Treap: 1023 keys inserted in SORTED order, height < 60: {} (a plain binary search tree: 1023)\n", .{h < 60});
    var count: u32 = 0;
    var it = treap.inorderIterator();
    var prev: u32 = 0;
    var sorted = true;
    while (it.next()) |node| {
        if (node.key <= prev) sorted = false;
        prev = node.key;
        count += 1;
    }
    std.debug.print("Zig std.Treap: an in-order walk visits {} nodes, keys ascending: {}\n", .{ count, sorted });
}
