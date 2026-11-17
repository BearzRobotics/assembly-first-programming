//! pcilist: list the PCI devices of THIS machine as an ordinary user, from /sys/bus/pci/devices/*/config.
//! The kernel lets any user read the first 64 bytes of every device's configuration space (the standard header).
const std = @import("std");
const pci = @import("pcidecode.zig");

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    var out_buf: [4096]u8 = undefined;
    var w = std.Io.File.stdout().writer(io, &out_buf);

    var dir = std.Io.Dir.openDirAbsolute(io, "/sys/bus/pci/devices", .{ .iterate = true }) catch |e| {
        try w.interface.print("pcilist: cannot open /sys/bus/pci/devices: {s}\n", .{@errorName(e)});
        try w.interface.flush();
        std.process.exit(1);
    };
    defer dir.close(io);

    var names: std.ArrayList([]const u8) = .empty;
    var it = dir.iterate();
    while (try it.next(io)) |entry| try names.append(init.arena.allocator(), try init.arena.allocator().dupe(u8, entry.name));
    std.mem.sort([]const u8, names.items, {}, struct {
        fn lt(_: void, a: []const u8, b: []const u8) bool {
            return std.mem.lessThan(u8, a, b);
        }
    }.lt);

    for (names.items) |name| {
        var path_buf: [128]u8 = undefined;
        const path = try std.fmt.bufPrint(&path_buf, "/sys/bus/pci/devices/{s}/config", .{name});
        var f = try std.Io.Dir.openFileAbsolute(io, path, .{});
        defer f.close(io);
        var hdr: [64]u8 = undefined;
        const n = try f.readPositionalAll(io, &hdr, 0);
        if (n < 64) continue;
        const vendor = std.mem.readInt(u16, hdr[0..2], .little);
        const device = std.mem.readInt(u16, hdr[2..4], .little);
        try w.interface.print("{s} {x:0>4}:{x:0>4} class {x:0>2}{x:0>2} ({s}) header {x:0>2}\n", .{
            name, vendor, device, hdr[0x0B], hdr[0x0A], pci.className(hdr[0x0B], hdr[0x0A]), hdr[0x0E] & 0x7F,
        });
    }
    try w.interface.flush();
}
