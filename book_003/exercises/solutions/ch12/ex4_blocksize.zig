//! Exercise 4: for every device under ROOT/sys/block print  NAME LOGICAL PHYSICAL  (queue/logical_block_size and queue/physical_block_size).
const std = @import("std");
const sys = @import("sys");
const fsutil = @import("fsutil");

fn readNum(arena: std.mem.Allocator, path: [:0]const u8) ?u32 {
    const text = sys.readFileAlloc(arena, path, 64) catch return null;
    return std.fmt.parseInt(u32, std.mem.trim(u8, text, " \n"), 10) catch null;
}

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    var buf: [1024]u8 = undefined;
    var w = std.Io.File.stdout().writer(init.io, &buf);
    const out = &w.interface;
    defer out.flush() catch {};
    const args = try init.minimal.args.toSlice(arena);
    const root = args[1];
    const dir = try std.fmt.allocPrintSentinel(arena, "{s}/sys/block", .{root}, 0);
    const fd = try sys.openDir(dir);
    defer sys.close(fd);
    for (try fsutil.sortedNames(arena, fd)) |name| {
        const l = try std.fmt.allocPrintSentinel(arena, "{s}/{s}/queue/logical_block_size", .{ dir, name }, 0);
        const p = try std.fmt.allocPrintSentinel(arena, "{s}/{s}/queue/physical_block_size", .{ dir, name }, 0);
        try out.print("{s} {?d} {?d}\n", .{ name, readNum(arena, l), readNum(arena, p) });
    }
}
