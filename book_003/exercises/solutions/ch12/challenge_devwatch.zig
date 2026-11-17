//! Challenge: devwatch ROOT POLLS INTERVAL_MS prints a line when a device appears in or disappears from ROOT/sys/block ("added NAME", "removed NAME"),
//! polling POLLS times. (Real hotplug uses a netlink socket that delivers kernel uevents; polling is the portable, testable version.)
const std = @import("std");
const sys = @import("sys");
const fsutil = @import("fsutil");
const linux = std.os.linux;

fn snapshot(arena: std.mem.Allocator, dir: [:0]const u8) !std.StringHashMap(void) {
    var set = std.StringHashMap(void).init(arena);
    const fd = try sys.openDir(dir);
    defer sys.close(fd);
    for (try fsutil.sortedNames(arena, fd)) |n| try set.put(n, {});
    return set;
}

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    var buf: [1024]u8 = undefined;
    var w = std.Io.File.stdout().writer(init.io, &buf);
    const out = &w.interface;
    defer out.flush() catch {};
    const args = try init.minimal.args.toSlice(arena);
    const dir = try std.fmt.allocPrintSentinel(arena, "{s}/sys/block", .{args[1]}, 0);
    const polls = try std.fmt.parseInt(u32, args[2], 10);
    const interval_ms = try std.fmt.parseInt(u32, args[3], 10);
    var prev = try snapshot(arena, dir);
    try out.print("watching {d} devices\n", .{prev.count()});
    try out.flush();
    var i: u32 = 0;
    while (i < polls) : (i += 1) {
        var ts: linux.timespec = .{ .sec = @intCast(interval_ms / 1000), .nsec = @intCast((interval_ms % 1000) * 1_000_000) };
        _ = linux.nanosleep(&ts, null);
        const cur = try snapshot(arena, dir);
        var it = cur.keyIterator();
        while (it.next()) |k| if (!prev.contains(k.*)) try out.print("added {s}\n", .{k.*});
        var it2 = prev.keyIterator();
        while (it2.next()) |k| if (!cur.contains(k.*)) try out.print("removed {s}\n", .{k.*});
        try out.flush();
        prev = cur;
    }
}
