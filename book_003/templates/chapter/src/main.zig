const std = @import("std");

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    var buf: [256]u8 = undefined;
    var w = std.Io.File.stdout().writer(io, &buf);
    try w.interface.print("hello {d}\n", .{add(2, 3)});
    try w.interface.flush();
}

fn add(a: u32, b: u32) u32 {
    return a + b;
}

test "add" {
    try std.testing.expectEqual(@as(u32, 5), add(2, 3));
}
