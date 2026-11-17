//! vmmap [PID|self]                 every mapping of a process: range, permissions, size, kind, name
//! vmmap --summary [PID|self]       totals by kind
//! vmmap --where ADDR [PID|self]    which mapping holds an address (ADDR in hex)
//! vmmap --pages ADDR N [PID|self]  the pagemap flags of N pages starting at ADDR
//! vmmap --rollup [PID|self]        resident, proportional and shared/private totals from smaps_rollup
const std = @import("std");
const lib = @import("lib");
const vm = lib.vm;
const sys = lib.sys;

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    var obuf: [8192]u8 = undefined;
    var ow = std.Io.File.stdout().writer(io, &obuf);
    const out = &ow.interface;
    defer out.flush() catch {};

    var it = init.minimal.args.iterate();
    _ = it.next();
    var mode: enum { table, summary, where, pages, rollup } = .table;
    var pid: []const u8 = "self";
    var addr: usize = 0;
    var count: usize = 1;
    var positional: usize = 0;
    while (it.next()) |a| {
        if (std.mem.eql(u8, a, "--summary")) mode = .summary else if (std.mem.eql(u8, a, "--where")) mode = .where else if (std.mem.eql(u8, a, "--pages")) mode = .pages else if (std.mem.eql(u8, a, "--rollup")) mode = .rollup else {
            switch (mode) {
                .where, .pages => {
                    if (positional == 0) {
                        addr = std.fmt.parseInt(usize, a, 0) catch return usage(out);
                    } else if (positional == 1 and mode == .pages) {
                        count = std.fmt.parseInt(usize, a, 10) catch return usage(out);
                    } else pid = a;
                    positional += 1;
                    if (mode == .where and positional == 2) positional = 99;
                },
                else => pid = a,
            }
        }
    }

    var buf: [256 * 1024]u8 = undefined;
    const text = vm.readMaps(pid, &buf) catch {
        try out.print("vmmap: cannot read the maps of {s}\n", .{pid});
        return;
    };

    switch (mode) {
        .table => {
            try out.print("{s:<12} {s:<12} {s:<4} {s:>8}  {s:<6} {s}\n", .{ "START", "END", "PERM", "SIZE-KB", "KIND", "NAME" });
            var m = vm.Maps.init(text);
            while (m.next()) |r| {
                try out.print("{x:<12} {x:<12} {s:<4} {d:>8}  {s:<6} {s}\n", .{ r.start, r.end, &r.perms, r.size() / 1024, @tagName(vm.kindOf(r)), r.name });
            }
        },
        .summary => {
            const nkinds = std.enums.values(vm.Kind).len;
            var kb: [nkinds]usize = @splat(0);
            var n: [nkinds]usize = @splat(0);
            var m = vm.Maps.init(text);
            while (m.next()) |r| {
                const k = @intFromEnum(vm.kindOf(r));
                kb[k] += r.size() / 1024;
                n[k] += 1;
            }
            try out.print("{s:<8} {s:>8} {s:>10}\n", .{ "KIND", "REGIONS", "SIZE-KB" });
            for (std.enums.values(vm.Kind), 0..) |k, i| {
                if (n[i] > 0) try out.print("{s:<8} {d:>8} {d:>10}\n", .{ @tagName(k), n[i], kb[i] });
            }
        },
        .where => {
            if (vm.findRegion(text, addr)) |r| {
                try out.print("0x{x}: in {x}-{x} {s} {s} {s}; {d} bytes into it\n", .{ addr, r.start, r.end, &r.perms, @tagName(vm.kindOf(r)), r.name, addr - r.start });
            } else try out.print("0x{x}: not mapped\n", .{addr});
        },
        .pages => {
            const ps = sys.pageSize();
            var i: usize = 0;
            while (i < count) : (i += 1) {
                const a = addr / ps * ps + i * ps;
                const p = vm.pageInfo(pid, a) catch {
                    try out.print("0x{x}: cannot read pagemap\n", .{a});
                    continue;
                };
                try out.print("0x{x}: present={} swapped={} file/shared={} exclusive={} soft-dirty={}\n", .{ a, p.present(), p.swapped(), p.fileOrShared(), p.exclusive(), p.softDirty() });
            }
        },
        .rollup => {
            var path: [64:0]u8 = undefined;
            var sb: [4096]u8 = undefined;
            const s = try sys.readFile(try std.fmt.bufPrintSentinel(&path, "/proc/{s}/smaps_rollup", .{pid}, 0), &sb);
            var lines = std.mem.splitScalar(u8, s, '\n');
            _ = lines.next(); // the header line is a fake mapping
            while (lines.next()) |l| {
                inline for (.{ "Rss", "Pss", "Shared_Clean", "Shared_Dirty", "Private_Clean", "Private_Dirty", "Anonymous" }) |k| {
                    if (std.mem.startsWith(u8, l, k ++ ":")) try out.print("{s}\n", .{l});
                }
            }
        },
    }
}

fn usage(out: *std.Io.Writer) !void {
    try out.print("usage: vmmap [--summary | --rollup] [PID|self]\n       vmmap --where ADDR [PID|self]\n       vmmap --pages ADDR N [PID|self]\n", .{});
}
