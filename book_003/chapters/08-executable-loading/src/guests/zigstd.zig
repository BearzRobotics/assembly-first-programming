//! An ordinary Zig program: the standard library's start-up code runs first (it reads the auxiliary vector, sets up thread-local
//! storage from the program headers, then calls main).  If the loader's stack and AT_PHDR are right, it works unchanged.
const std = @import("std");

pub fn main(init: std.process.Init) !void {
    var buf: [512]u8 = undefined;
    var w = std.Io.File.stdout().writer(init.io, &buf);
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    try w.interface.print("hello from the Zig standard library; {d} argument(s):", .{args.len - 1});
    for (args[1..]) |a| try w.interface.print(" [{s}]", .{a});
    try w.interface.print("\nthread-local counter: {d}\n", .{bump()});
    try w.interface.flush();
}

threadlocal var counter: u32 = 40;

fn bump() u32 {
    counter += 2;
    return counter;
}
