const std = @import("std");
const Rec = extern struct { tag: u8, len: u32, flags: u16, id: u64 };
pub fn main(init: std.process.Init) !void {
    var buf: [256]u8 = undefined;
    var w = std.Io.File.stdout().writer(init.io, &buf);
    try w.interface.print("Zig sizeof={d} align={d} tag={d} len={d} flags={d} id={d}\n", .{
        @sizeOf(Rec),          @alignOf(Rec),           @offsetOf(Rec, "tag"),
        @offsetOf(Rec, "len"), @offsetOf(Rec, "flags"), @offsetOf(Rec, "id"),
    });
    try w.interface.flush();
}
