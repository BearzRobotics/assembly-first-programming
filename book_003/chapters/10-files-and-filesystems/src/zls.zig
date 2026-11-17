//! zls: a small ls. `zls [-l] [-a] DIR...` lists each directory, sorted.
//! -l  mode, link count (regular files only), size (regular files only), name, and " -> target" for a symbolic link
//! -a  also names beginning with a dot
//! Directory sizes and directory link counts are filesystem-specific, so they are printed as `-`.
const std = @import("std");
const sys = @import("sys");
const fsutil = @import("fsutil");

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const arena = init.arena.allocator();
    var buf: [4096]u8 = undefined;
    var w = std.Io.File.stdout().writer(io, &buf);
    const out = &w.interface;
    defer out.flush() catch {};

    const args = try init.minimal.args.toSlice(arena);
    var long = false;
    var all = false;
    var dirs: std.ArrayList([:0]const u8) = .empty;
    for (args[1..]) |a| {
        if (std.mem.eql(u8, a, "-l")) long = true else if (std.mem.eql(u8, a, "-a")) all = true else if (std.mem.eql(u8, a, "-la") or std.mem.eql(u8, a, "-al")) {
            long = true;
            all = true;
        } else try dirs.append(arena, a);
    }
    if (dirs.items.len == 0) try dirs.append(arena, ".");

    for (dirs.items, 0..) |dir_path, i| {
        if (dirs.items.len > 1) try out.print("{s}{s}:\n", .{ if (i > 0) "\n" else "", dir_path });
        const dfd = sys.openDir(dir_path) catch |e| {
            try out.print("zls: {s}: {s}\n", .{ dir_path, @errorName(e) });
            continue;
        };
        defer sys.close(dfd);
        for (try fsutil.sortedNames(arena, dfd)) |name| {
            if (!all and name[0] == '.') continue;
            if (!long) {
                try out.print("{s}\n", .{name});
                continue;
            }
            const st = sys.statx(dfd, name, false) catch |e| {
                try out.print("?????????? {s}  ({s})\n", .{ name, @errorName(e) });
                continue;
            };
            const ms = fsutil.modeString(st.mode);
            const is_reg = (st.mode & std.os.linux.S.IFMT) == std.os.linux.S.IFREG;
            try out.print("{s} ", .{ms});
            if (is_reg) try out.print("{d:>2} {d:>7} ", .{ st.nlink, st.size }) else try out.print(" -       - ", .{});
            try out.print("{s}", .{name});
            if ((st.mode & std.os.linux.S.IFMT) == std.os.linux.S.IFLNK) {
                var tbuf: [512]u8 = undefined;
                const target = try sys.readlink(try std.fmt.allocPrintSentinel(arena, "{s}/{s}", .{ dir_path, name }, 0), &tbuf);
                try out.print(" -> {s}", .{target});
            }
            try out.print("\n", .{});
        }
    }
}
