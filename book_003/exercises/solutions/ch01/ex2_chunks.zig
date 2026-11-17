// Exercise 2: write 1000 bytes through a buffer of N bytes. How many system calls does it take? (usage: ex2_chunks N)
const std = @import("std");

pub fn main(init: std.process.Init) !void {
    var it = std.process.Args.Iterator.init(init.minimal.args);
    _ = it.next();
    const n = try std.fmt.parseInt(usize, it.next() orelse return error.Usage, 10);
    var storage: [1000]u8 = undefined;
    var w = std.Io.File.stdout().writer(init.io, storage[0..n]);
    for (0..1000) |_| try w.interface.writeByte('x');
    try w.interface.flush();
}
