//! hello_std: one line of output on Zig's standard start-up code (std/start.zig).
const std = @import("std");

pub fn main(init: std.process.Init) !void {
    var buf: [64]u8 = undefined;
    var w = std.Io.File.stdout().writer(init.io, &buf);
    try w.interface.writeAll("hello\n");
    try w.interface.flush();
}
