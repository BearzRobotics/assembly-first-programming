//! aslr: print three addresses of this process: a stack variable, a fresh mapping, and a function of the program itself.
//! Run it many times to see which of them the kernel moves (address-space layout randomization).
const std = @import("std");

var global: u32 = 0;

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    var local: u32 = 0;
    const map = try std.heap.page_allocator.alloc(u8, 4096);
    var buf: [256]u8 = undefined;
    var w = std.Io.File.stdout().writer(io, &buf);
    try w.interface.print("stack 0x{x}\nmmap  0x{x}\ncode  0x{x}\ndata  0x{x}\n", .{
        @intFromPtr(&local),
        @intFromPtr(map.ptr),
        @intFromPtr(&main),
        @intFromPtr(&global),
    });
    try w.interface.flush();
}
