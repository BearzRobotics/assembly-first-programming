// Level 4: the Zig standard library. std.Io.File writes through the I/O interface the runtime hands to main.
const std = @import("std");

pub fn main(init: std.process.Init) !void {
    var buf: [64]u8 = undefined;
    var w = std.Io.File.stdout().writer(init.io, &buf);
    try w.interface.writeAll("hello, stack\n");
    try w.interface.flush();
}
