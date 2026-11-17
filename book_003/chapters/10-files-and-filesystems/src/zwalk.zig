//! zwalk: walk a directory tree and print it, one name per line, indented by depth.
//! `zwalk DIR` does not follow symbolic links (it uses lstat semantics): a link to a directory is reported, not entered.
//! `zwalk --follow DIR` enters them, and remembers the (device, inode) of every directory on the path it is walking,
//! so a link that points back up the tree is reported as a cycle instead of being walked forever.
const std = @import("std");
const sys = @import("sys");
const fsutil = @import("fsutil");
const linux = std.os.linux;

const Id = struct { dev_major: u32, dev_minor: u32, ino: u64 };

const Walker = struct {
    arena: std.mem.Allocator,
    out: *std.Io.Writer,
    follow: bool,
    path_ids: std.ArrayList(Id) = .empty, // the directories between the root and the current one
    dirs: usize = 0,
    files: usize = 0,
    links: usize = 0,
    cycles: usize = 0,

    fn walk(self: *Walker, path: [:0]const u8, depth: usize) anyerror!void {
        const dfd = sys.openDir(path) catch |e| {
            try self.out.print("{s}[{s}: {s}]\n", .{ indent(depth), path, @errorName(e) });
            return;
        };
        defer sys.close(dfd);
        for (try fsutil.sortedNames(self.arena, dfd)) |name| {
            const child = try fsutil.joinZ(self.arena, path, name);
            const lst = try sys.statx(sys.cwd, child, false);
            const kind = lst.mode & linux.S.IFMT;
            if (kind == linux.S.IFLNK) {
                self.links += 1;
                var tbuf: [512]u8 = undefined;
                const target = try sys.readlink(child, &tbuf);
                try self.out.print("{s}{s} -> {s}\n", .{ indent(depth), name, target });
                if (!self.follow) continue;
                const tst = sys.statx(sys.cwd, child, true) catch continue; // a dangling link
                if ((tst.mode & linux.S.IFMT) != linux.S.IFDIR) continue;
                try self.enter(child, tst, depth + 1, true);
            } else if (kind == linux.S.IFDIR) {
                self.dirs += 1;
                try self.out.print("{s}{s}/\n", .{ indent(depth), name });
                try self.enter(child, lst, depth + 1, false);
            } else {
                self.files += 1;
                try self.out.print("{s}{s}\n", .{ indent(depth), name });
            }
        }
    }

    fn enter(self: *Walker, path: [:0]const u8, st: sys.Stat, depth: usize, via_link: bool) anyerror!void {
        const id: Id = .{ .dev_major = st.dev_major, .dev_minor = st.dev_minor, .ino = st.ino };
        for (self.path_ids.items) |seen| {
            if (std.meta.eql(seen, id)) {
                self.cycles += 1;
                try self.out.print("{s}[cycle: {s} is a directory already being walked]\n", .{ indent(depth), path });
                return;
            }
        }
        _ = via_link;
        try self.path_ids.append(self.arena, id);
        defer _ = self.path_ids.pop();
        try self.walk(path, depth);
    }
};

fn indent(depth: usize) []const u8 {
    const spaces = "                                                                ";
    return spaces[0..@min(depth * 2, spaces.len)];
}

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const arena = init.arena.allocator();
    var buf: [4096]u8 = undefined;
    var w = std.Io.File.stdout().writer(io, &buf);
    const out = &w.interface;
    defer out.flush() catch {};

    const args = try init.minimal.args.toSlice(arena);
    var follow = false;
    var root: [:0]const u8 = ".";
    for (args[1..]) |a| {
        if (std.mem.eql(u8, a, "--follow")) follow = true else root = a;
    }
    var walker: Walker = .{ .arena = arena, .out = out, .follow = follow };
    const rst = try sys.statx(sys.cwd, root, true);
    try walker.path_ids.append(arena, .{ .dev_major = rst.dev_major, .dev_minor = rst.dev_minor, .ino = rst.ino });
    try out.print("{s}/\n", .{root});
    try walker.walk(root, 1);
    try out.print("{d} directories, {d} files, {d} symbolic links, {d} cycles\n", .{ walker.dirs, walker.files, walker.links, walker.cycles });
}
