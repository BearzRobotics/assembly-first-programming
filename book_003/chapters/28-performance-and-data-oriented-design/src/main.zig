//! perflab: the measuring tools of Chapter 28 behind one command.
//!   perflab clock | layout [N] | cache | alloc NAME | batch [MODE] | hot | perf
const std = @import("std");
const linux = std.os.linux;
const clocklab = @import("clocklab.zig");
const layout = @import("layout.zig");
const cachelab = @import("cachelab.zig");
const alloclab = @import("alloclab.zig");
const batchlab = @import("batchlab.zig");
const hotlab = @import("hotlab.zig");
const perfprobe = @import("perfprobe.zig");

pub fn main(init: std.process.Init) !void {
    var buf: [8192]u8 = undefined;
    var ow = std.Io.File.stdout().writer(init.io, &buf);
    const w = &ow.interface;
    const alloc = init.gpa;
    var all: std.ArrayList([]const u8) = .empty;
    defer all.deinit(alloc);
    var it = init.minimal.args.iterate();
    _ = it.next();
    while (it.next()) |a| try all.append(alloc, a);
    if (all.items.len == 0) {
        try w.writeAll("usage: perflab clock | layout [N] | cache | alloc NAME | batch [MODE] | hot | perf\n");
        try w.flush();
        linux.exit_group(2);
    }
    const cmd = all.items[0];
    const rest = all.items[1..];
    if (std.mem.eql(u8, cmd, "clock")) try clocklab.run(w, alloc, rest) else if (std.mem.eql(u8, cmd, "layout")) try layout.run(w, alloc, rest) else if (std.mem.eql(u8, cmd, "cache")) try cachelab.run(w, alloc, rest) else if (std.mem.eql(u8, cmd, "alloc")) try alloclab.run(w, alloc, rest) else if (std.mem.eql(u8, cmd, "batch")) try batchlab.run(w, rest) else if (std.mem.eql(u8, cmd, "hot")) try hotlab.run(w, rest) else if (std.mem.eql(u8, cmd, "perf")) try perfprobe.run(w) else {
        try w.writeAll("unknown command\n");
        try w.flush();
        linux.exit_group(2);
    }
    try w.flush();
}

test {
    _ = @import("bench.zig");
    _ = layout;
    _ = cachelab;
}
