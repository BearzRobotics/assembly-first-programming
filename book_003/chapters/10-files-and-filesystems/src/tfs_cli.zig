//! tfs: the command-line tool for TFS1 images.
//!   tfs mkfs [--time T] IMAGE BLOCKS INODES     create (or overwrite) IMAGE with a new file system
//!   tfs info IMAGE                              the superblock and the region map
//!   tfs ls IMAGE [PATH]                         list a directory      tfs tree IMAGE   the whole tree
//!   tfs put [--time T] IMAGE HOSTFILE PATH      copy a host file into the image     tfs get IMAGE PATH   write a file to stdout
//!   tfs mkdir [--time T] IMAGE PATH             tfs rm [--time T] IMAGE PATH
//!   tfs fsck IMAGE                              check; exit status 1 if a problem was found
//! --time T sets the modification time stored (seconds since 1970) so that images are reproducible; the default is the clock.
const std = @import("std");
const sys = @import("sys");
const tfs = @import("tfs");
const linux = std.os.linux;

fn nowSeconds() u32 {
    var ts: linux.timespec = undefined;
    _ = linux.clock_gettime(.REALTIME, &ts);
    return @intCast(ts.sec);
}

pub fn main(init: std.process.Init) !u8 {
    const io = init.io;
    const arena = init.arena.allocator();
    var buf: [4096]u8 = undefined;
    var w = std.Io.File.stdout().writer(io, &buf);
    const out = &w.interface;
    defer out.flush() catch {};

    const argv = try init.minimal.args.toSlice(arena);
    var now: u32 = nowSeconds();
    var pos: std.ArrayList([:0]const u8) = .empty;
    var i: usize = 1;
    while (i < argv.len) : (i += 1) {
        if (std.mem.eql(u8, argv[i], "--time") and i + 1 < argv.len) {
            i += 1;
            now = try std.fmt.parseInt(u32, argv[i], 10);
        } else try pos.append(arena, argv[i]);
    }
    const a = pos.items;
    if (a.len < 2) return usage(out);
    const cmd = a[0];

    run(init, out, arena, cmd, a[1..], now) catch |e| {
        out.flush() catch {};
        var ebuf: [256]u8 = undefined;
        var ew = std.Io.File.stderr().writer(io, &ebuf);
        try ew.interface.print("tfs {s}: {s}\n", .{ cmd, @errorName(e) });
        try ew.interface.flush();
        return 2;
    };
    if (std.mem.eql(u8, cmd, "fsck") and fsck_failed) return 1;
    return 0;
}

var fsck_failed = false;

fn usage(out: *std.Io.Writer) !u8 {
    try out.print("usage: tfs mkfs|info|ls|tree|put|get|mkdir|rm|fsck IMAGE ...\n", .{});
    return 2;
}

fn openImage(path: [:0]const u8, writable: bool) !tfs.Image {
    const fd = try sys.open(path, .{ .ACCMODE = if (writable) .RDWR else .RDONLY, .CLOEXEC = true }, 0);
    return tfs.Image.open(fd);
}

fn run(init: std.process.Init, out: *std.Io.Writer, arena: std.mem.Allocator, cmd: []const u8, a: []const [:0]const u8, now: u32) !void {
    _ = init;
    if (std.mem.eql(u8, cmd, "mkfs")) {
        if (a.len != 3) return error.BadArgument;
        const blocks = try std.fmt.parseInt(u32, a[1], 10);
        const inodes = try std.fmt.parseInt(u32, a[2], 10);
        const fd = try sys.open(a[0], .{ .ACCMODE = .RDWR, .CREAT = true, .TRUNC = true, .CLOEXEC = true }, 0o644);
        defer sys.close(fd);
        try sys.ftruncate(fd, @as(u64, blocks) * tfs.block_size); // a sparse file: the zeroed blocks cost nothing until written
        const img = try tfs.Image.format(fd, blocks, inodes, now);
        try out.print("{s}: {d} blocks of {d} bytes, {d} inodes, data starts at block {d}\n", .{ a[0], blocks, tfs.block_size, inodes, img.sb.data_start });
    } else if (std.mem.eql(u8, cmd, "info")) {
        var img = try openImage(a[0], false);
        defer sys.close(img.fd);
        const s = img.sb;
        try out.print("magic            TFS1\nblock size       {d}\ntotal blocks     {d}\ninodes           {d}\n", .{ tfs.block_size, s.total_blocks, s.inode_count });
        try out.print("free blocks      {d}\nfree inodes      {d}\nroot inode       {d}\n", .{ s.free_blocks, s.free_inodes, s.root });
        try out.print("block 0          superblock\nblock {d}          inode bitmap\n", .{s.inode_bitmap_start});
        try out.print("blocks {d}..{d}     block bitmap\n", .{ s.block_bitmap_start, s.inode_table_start - 1 });
        try out.print("blocks {d}..{d}     inode table\n", .{ s.inode_table_start, s.data_start - 1 });
        try out.print("blocks {d}..{d}   data\n", .{ s.data_start, s.total_blocks - 1 });
        _ = &img;
    } else if (std.mem.eql(u8, cmd, "ls")) {
        var img = try openImage(a[0], false);
        defer sys.close(img.fd);
        const path: []const u8 = if (a.len > 1) a[1] else "/";
        const dir = try img.lookup(arena, path);
        const entries = try img.readdir(arena, dir);
        std.mem.sort(tfs.Entry, entries, {}, struct {
            fn lt(_: void, x: tfs.Entry, y: tfs.Entry) bool {
                return std.mem.lessThan(u8, x.name, y.name);
            }
        }.lt);
        for (entries) |e| {
            const inode = try img.readInode(e.ino);
            try out.print("{c} {d:>7} {s}{s}\n", .{ @as(u8, if (inode.isDir()) 'd' else '-'), inode.size, e.name, @as([]const u8, if (inode.isDir()) "/" else "") });
        }
    } else if (std.mem.eql(u8, cmd, "tree")) {
        var img = try openImage(a[0], false);
        defer sys.close(img.fd);
        try out.print("/\n", .{});
        try tree(&img, arena, out, img.sb.root, 1);
    } else if (std.mem.eql(u8, cmd, "put")) {
        if (a.len != 3) return error.BadArgument;
        var img = try openImage(a[0], true);
        defer sys.close(img.fd);
        const hostfd = try sys.open(a[1], .{ .ACCMODE = .RDONLY, .CLOEXEC = true }, 0);
        defer sys.close(hostfd);
        const st = try sys.fstatx(hostfd);
        const data = try arena.alloc(u8, st.size);
        try sys.preadAll(hostfd, data, 0);
        try img.put(arena, a[2], data, now);
    } else if (std.mem.eql(u8, cmd, "get")) {
        var img = try openImage(a[0], false);
        defer sys.close(img.fd);
        const data = try img.get(arena, a[1]);
        try out.writeAll(data);
    } else if (std.mem.eql(u8, cmd, "mkdir")) {
        var img = try openImage(a[0], true);
        defer sys.close(img.fd);
        try img.mkdir(arena, a[1], now);
    } else if (std.mem.eql(u8, cmd, "rm")) {
        var img = try openImage(a[0], true);
        defer sys.close(img.fd);
        try img.remove(arena, a[1], now);
    } else if (std.mem.eql(u8, cmd, "fsck")) {
        var img = try openImage(a[0], false);
        defer sys.close(img.fd);
        const rep = try img.fsck(arena);
        for (rep.problems.items) |p| try out.print("problem: {s}\n", .{p});
        try out.print("{d} inodes in use ({d} directories, {d} files), {d} blocks in use of {d}\n", .{ rep.inodes_used, rep.dirs, rep.files, rep.blocks_used, img.sb.total_blocks });
        if (rep.problems.items.len == 0) try out.print("clean\n", .{}) else {
            try out.print("{d} problems\n", .{rep.problems.items.len});
            fsck_failed = true;
        }
    } else return error.BadArgument;
}

fn tree(img: *tfs.Image, arena: std.mem.Allocator, out: *std.Io.Writer, dir: u32, depth: usize) !void {
    const entries = try img.readdir(arena, dir);
    std.mem.sort(tfs.Entry, entries, {}, struct {
        fn lt(_: void, x: tfs.Entry, y: tfs.Entry) bool {
            return std.mem.lessThan(u8, x.name, y.name);
        }
    }.lt);
    for (entries) |e| {
        const inode = try img.readInode(e.ino);
        for (0..depth) |_| try out.print("  ", .{});
        if (inode.isDir()) {
            try out.print("{s}/\n", .{e.name});
            try tree(img, arena, out, e.ino, depth + 1);
        } else try out.print("{s} ({d} bytes)\n", .{ e.name, inode.size });
    }
}
