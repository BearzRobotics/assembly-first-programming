//! Exercise 6: how many I/O requests does it take to read the first MiB of a file? One 512-byte sector at a time, or 128 KiB at a time.
//! Prints the request counts that blk.Dev counted (they are exact and do not depend on the machine).
const std = @import("std");
const sys = @import("sys");
const blk = @import("blk");

pub fn main(init: std.process.Init) !void {
    var buf: [512]u8 = undefined;
    var w = std.Io.File.stdout().writer(init.io, &buf);
    const out = &w.interface;
    defer out.flush() catch {};
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    var dev = try blk.Dev.open(args[1], false);
    defer dev.close();
    const mib = 2048; // sectors
    var one: [512]u8 = undefined;
    var lba: u64 = 0;
    while (lba < mib) : (lba += 1) try dev.read(lba, &one);
    try out.print("1 MiB in 512-byte requests: {d} requests\n", .{dev.reads});
    dev.reads = 0;
    var big: [128 * 512]u8 = undefined;
    lba = 0;
    while (lba < mib) : (lba += 128) try dev.read(lba, &big);
    try out.print("1 MiB in 128 KiB requests: {d} requests\n", .{dev.reads});
}
