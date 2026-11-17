//! Exercise 3: zdu DIR prints the total size in bytes of the regular files below DIR, counting a file once however many names it has
//! (hard links share a device and inode number) and not following symbolic links.
const std = @import("std");
const sys = @import("sys");
const fsutil = @import("fsutil");
const linux = std.os.linux;

const Id = struct { dev_major: u32, dev_minor: u32, ino: u64 };

fn walk(arena: std.mem.Allocator, path: [:0]const u8, seen: *std.AutoHashMap(Id, void), total: *u64) anyerror!void {
    const dfd = try sys.openDir(path);
    defer sys.close(dfd);
    for (try fsutil.sortedNames(arena, dfd)) |name| {
        const child = try fsutil.joinZ(arena, path, name);
        const st = try sys.statx(sys.cwd, child, false);
        switch (st.mode & linux.S.IFMT) {
            linux.S.IFDIR => try walk(arena, child, seen, total),
            linux.S.IFREG => {
                const gop = try seen.getOrPut(.{ .dev_major = st.dev_major, .dev_minor = st.dev_minor, .ino = st.ino });
                if (!gop.found_existing) total.* += st.size;
            },
            else => {}, // symbolic links, devices, sockets: not counted
        }
    }
}

pub fn main(init: std.process.Init) !void {
    var buf: [512]u8 = undefined;
    var w = std.Io.File.stdout().writer(init.io, &buf);
    const out = &w.interface;
    defer out.flush() catch {};
    const arena = init.arena.allocator();
    const args = try init.minimal.args.toSlice(arena);
    var seen = std.AutoHashMap(Id, void).init(arena);
    var total: u64 = 0;
    try walk(arena, args[1], &seen, &total);
    try out.print("{d} bytes in {d} files\n", .{ total, seen.count() });
}
