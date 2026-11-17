//! sysview: a device inspection utility built on /sys and /proc. All paths are relative to a root (default "/"), so the
//! same code runs on this machine and on the fixture directory the chapter's tests use.
//!   sysview [--root DIR] block     block devices: number, size, flags, model, partitions   (/sys/block, /sys/class/block)
//!   sysview [--root DIR] net       network interfaces: address, state, MTU                  (/sys/class/net)
//!   sysview [--root DIR] cpu       processors: how many, which model                        (/sys/devices/system/cpu, /proc/cpuinfo)
//!   sysview [--root DIR] mem       memory                                                   (/proc/meminfo)
//!   sysview [--root DIR] uevent NAME   the kernel's own description of a block device        (/sys/class/block/NAME/uevent)
const std = @import("std");
const sys = @import("sys");
const fsutil = @import("fsutil");

var root: []const u8 = "";
var arena: std.mem.Allocator = undefined;

fn path(comptime fmt: []const u8, args: anytype) ![:0]u8 {
    const rel = try std.fmt.allocPrint(arena, fmt, args);
    return std.fmt.allocPrintSentinel(arena, "{s}{s}", .{ root, rel }, 0);
}

/// One small sysfs/proc file, with the trailing newline removed; null if it does not exist or cannot be read.
fn attr(comptime fmt: []const u8, args: anytype) ?[]const u8 {
    const p = path(fmt, args) catch return null;
    const text = sys.readFileAlloc(arena, p, 1 << 16) catch return null;
    return std.mem.trimEnd(u8, text, "\n ");
}

fn attrInt(comptime fmt: []const u8, args: anytype) ?u64 {
    const t = attr(fmt, args) orelse return null;
    return std.fmt.parseInt(u64, t, 10) catch null;
}

fn listDir(p: [:0]const u8) ![][:0]const u8 {
    const fd = try sys.openDir(p);
    defer sys.close(fd);
    return fsutil.sortedNames(arena, fd);
}

fn block(out: *std.Io.Writer) !void {
    const names = listDir(try path("/sys/block", .{})) catch return error.NoSysfs;
    try out.print("{s:<10} {s:<7} {s:>14}  {s:<3} {s:<3} {s:<4} {s}\n", .{ "name", "maj:min", "bytes", "ro", "rm", "rota", "model / partitions" });
    for (names) |name| {
        const devnum = attr("/sys/block/{s}/dev", .{name}) orelse "?";
        // /sys/block/NAME/size counts 512-byte sectors whatever the device's logical sector size (kernel documentation, sysfs-block)
        const sectors = attrInt("/sys/block/{s}/size", .{name}) orelse 0;
        const ro = attr("/sys/block/{s}/ro", .{name}) orelse "?";
        const rm = attr("/sys/block/{s}/removable", .{name}) orelse "?";
        const rota = attr("/sys/block/{s}/queue/rotational", .{name}) orelse "?";
        const model = attr("/sys/block/{s}/device/model", .{name}) orelse "-";
        try out.print("{s:<10} {s:<7} {d:>14}  {s:<3} {s:<3} {s:<4} {s}", .{ name, devnum, sectors * 512, ro, rm, rota, model });
        // partitions are directories inside the device directory that have their own "partition" file
        const dirs = listDir(try path("/sys/block/{s}", .{name})) catch &.{};
        var first = true;
        for (dirs) |d| {
            if (attr("/sys/block/{s}/{s}/partition", .{ name, d }) == null) continue;
            try out.print("{s}{s}", .{ if (first) "  [" else " ", d });
            first = false;
        }
        if (!first) try out.print("]", .{});
        try out.print("\n", .{});
    }
}

fn net(out: *std.Io.Writer) !void {
    const names = listDir(try path("/sys/class/net", .{})) catch return error.NoSysfs;
    try out.print("{s:<10} {s:<17} {s:<8} {s}\n", .{ "name", "address", "state", "mtu" });
    for (names) |name| {
        try out.print("{s:<10} {s:<17} {s:<8} {s}\n", .{
            name,
            attr("/sys/class/net/{s}/address", .{name}) orelse "?",
            attr("/sys/class/net/{s}/operstate", .{name}) orelse "?",
            attr("/sys/class/net/{s}/mtu", .{name}) orelse "?",
        });
    }
}

fn cpu(out: *std.Io.Writer) !void {
    const online = attr("/sys/devices/system/cpu/online", .{}) orelse "?";
    try out.print("online: {s}\n", .{online});
    const info = attr("/proc/cpuinfo", .{}) orelse return error.NoProc;
    var count: usize = 0;
    var model: []const u8 = "?";
    var lines = std.mem.splitScalar(u8, info, '\n');
    while (lines.next()) |l| {
        if (std.mem.startsWith(u8, l, "processor")) count += 1;
        if (std.mem.startsWith(u8, l, "model name") and std.mem.eql(u8, model, "?")) {
            const colon = std.mem.indexOfScalar(u8, l, ':') orelse continue;
            model = std.mem.trim(u8, l[colon + 1 ..], " ");
        }
    }
    try out.print("processors in /proc/cpuinfo: {d}\nmodel: {s}\n", .{ count, model });
}

fn mem(out: *std.Io.Writer) !void {
    const info = attr("/proc/meminfo", .{}) orelse return error.NoProc;
    var lines = std.mem.splitScalar(u8, info, '\n');
    while (lines.next()) |l| {
        if (std.mem.startsWith(u8, l, "MemTotal:") or std.mem.startsWith(u8, l, "MemAvailable:")) {
            var it = std.mem.tokenizeAny(u8, l, ": ");
            const key = it.next().?;
            const kb = try std.fmt.parseInt(u64, it.next().?, 10);
            try out.print("{s:<14} {d} KiB\n", .{ key, kb }); // the kernel's "kB" means 1024 bytes
        }
    }
}

fn uevent(out: *std.Io.Writer, name: []const u8) !void {
    const text = attr("/sys/class/block/{s}/uevent", .{name}) orelse return error.NotFound;
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |l| {
        const eq = std.mem.indexOfScalar(u8, l, '=') orelse continue;
        try out.print("{s:<9} = {s}\n", .{ l[0..eq], l[eq + 1 ..] });
    }
}

pub fn main(init: std.process.Init) !u8 {
    const io = init.io;
    arena = init.arena.allocator();
    var buf: [8192]u8 = undefined;
    var w = std.Io.File.stdout().writer(io, &buf);
    const out = &w.interface;
    defer out.flush() catch {};
    const argv = try init.minimal.args.toSlice(arena);
    var i: usize = 1;
    if (i + 1 < argv.len and std.mem.eql(u8, argv[i], "--root")) {
        root = std.mem.trimEnd(u8, argv[i + 1], "/");
        i += 2;
    }
    if (i >= argv.len) {
        try out.print("usage: sysview [--root DIR] block|net|cpu|mem|uevent NAME\n", .{});
        return 2;
    }
    const cmd = argv[i];
    const r = if (std.mem.eql(u8, cmd, "block")) block(out) else if (std.mem.eql(u8, cmd, "net")) net(out) else if (std.mem.eql(u8, cmd, "cpu")) cpu(out) else if (std.mem.eql(u8, cmd, "mem")) mem(out) else if (std.mem.eql(u8, cmd, "uevent") and i + 1 < argv.len) uevent(out, argv[i + 1]) else error.BadArgument;
    r catch |e| {
        out.flush() catch {};
        var ebuf: [256]u8 = undefined;
        var ew = std.Io.File.stderr().writer(io, &ebuf);
        try ew.interface.print("sysview {s}: {s}\n", .{ cmd, @errorName(e) });
        try ew.interface.flush();
        return 1;
    };
    return 0;
}
