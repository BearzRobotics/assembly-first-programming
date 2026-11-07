// Chapter 15: Zig's ArrayList (array / stack) and the intrusive DoublyLinkedList (the node lives INSIDE your struct).
const std = @import("std");
const Item = struct {
    value: u32,
    node: std.DoublyLinkedList.Node = .{},
};
pub fn main() !void {
    const alloc = std.heap.page_allocator;
    var stack: std.ArrayList(u32) = .empty;
    defer stack.deinit(alloc);
    try stack.append(alloc, 1);
    try stack.append(alloc, 2);
    try stack.append(alloc, 3);
    std.debug.print("Zig ArrayList as a stack: pushed 1,2,3, popped {} {} {}\n", .{ stack.pop().?, stack.pop().?, stack.pop().? });
    var items = [_]Item{ .{ .value = 10 }, .{ .value = 20 }, .{ .value = 30 } };
    var list: std.DoublyLinkedList = .{};
    list.prepend(&items[0].node);
    list.prepend(&items[1].node);
    list.append(&items[2].node);
    std.debug.print("Zig DoublyLinkedList (no allocation: nodes are fields of the items), front to back:", .{});
    var it = list.first;
    while (it) |n| : (it = n.next) {
        const item: *Item = @fieldParentPtr("node", n);
        std.debug.print(" {}", .{item.value});
    }
    std.debug.print("   (node size {} bytes)\n", .{@sizeOf(std.DoublyLinkedList.Node)});
}
