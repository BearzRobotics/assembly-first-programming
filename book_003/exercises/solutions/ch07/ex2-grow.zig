// Exercise 2: when can a block grow in place?  A block can absorb the free block that follows it, and nothing else.
const std = @import("std");
const alloclib = @import("alloclib");

pub fn main(init: std.process.Init) !void {
    var buf: [1024]u8 = undefined;
    var fw = std.Io.File.stdout().writer(init.io, &buf);
    const w = &fw.interface;
    defer w.flush() catch {};
    var storage: [1024]u8 align(256) = undefined;
    var fl = alloclib.freelist.FreeList.init(&storage, .first_fit);
    const a = fl.allocator();

    const x = try a.alloc(u8, 100); // block at +0, the rest of the buffer is one free block behind it
    try w.print("grow 100 -> 400 with a free neighbour: {}\n", .{a.resize(x, 400)});
    const y = try a.alloc(u8, 100); // now a used block sits behind x's (grown) block
    _ = y;
    const x2 = x.ptr[0..400];
    try w.print("grow 400 -> 600 with a used neighbour: {}\n", .{a.resize(x2, 600)});
    try w.print("shrink 400 -> 50 always works: {}\n", .{a.resize(x2, 50)});
    const x3 = x.ptr[0..50];
    try w.print("and the tail became a free block, so growing back to 400: {}\n", .{a.resize(x3, 400)});
    try fl.check();
}
