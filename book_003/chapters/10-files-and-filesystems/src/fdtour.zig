//! fdtour: seven small experiments on file descriptors, one per section 10.2 of the chapter.
//! It works in the directory given as argument (created by the program, removed at the end).
const std = @import("std");
const sys = @import("sys");
const linux = std.os.linux;

var out: *std.Io.Writer = undefined;

fn say(comptime fmt: []const u8, args: anytype) !void {
    try out.print(fmt, args);
}

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const arena = init.arena.allocator();
    var buf: [4096]u8 = undefined;
    var w = std.Io.File.stdout().writer(io, &buf);
    out = &w.interface;
    defer out.flush() catch {};

    const args = try init.minimal.args.toSlice(arena);
    const dir: [:0]const u8 = if (args.len > 1) args[1] else "out/fdtour.d";
    sys.mkdir(dir, 0o755) catch |e| if (e != error.EEXIST) return e;
    const file = try std.fmt.allocPrintSentinel(arena, "{s}/data", .{dir}, 0);
    _ = linux.syscall1(.umask, 0o022); // set the umask explicitly so the output does not depend on the caller's

    // 1. Two opens, two offsets; a dup, one offset.
    {
        try say("1. descriptors and offsets\n", .{});
        const fd0 = try sys.open(file, .{ .ACCMODE = .RDWR, .CREAT = true, .TRUNC = true }, 0o666);
        defer sys.close(fd0);
        try sys.writeAll(fd0, "0123456789");
        const a = try sys.open(file, .{ .ACCMODE = .RDONLY }, 0);
        defer sys.close(a);
        const b = try sys.open(file, .{ .ACCMODE = .RDONLY }, 0);
        defer sys.close(b);
        const c = try sys.dup(a);
        defer sys.close(c);
        var two: [2]u8 = undefined;
        _ = try sys.read(a, &two);
        _ = try sys.read(b, &two);
        _ = try sys.read(b, &two);
        try say("   a read 2 bytes; b read 4 bytes; offsets now: a={d} b={d} c(dup of a)={d}\n", .{
            try sys.lseek(a, 0, 1), try sys.lseek(b, 0, 1), try sys.lseek(c, 0, 1),
        });
    }

    // 2. O_APPEND moves the write to the end whatever the offset says.
    {
        try say("2. O_APPEND\n", .{});
        const fd = try sys.open(file, .{ .ACCMODE = .WRONLY, .APPEND = true }, 0);
        defer sys.close(fd);
        _ = try sys.lseek(fd, 0, 0);
        try sys.writeAll(fd, "AB");
        const st = try sys.fstatx(fd);
        try say("   seek to 0, write 2 bytes: the file is {d} bytes long and the offset is {d}\n", .{ st.size, try sys.lseek(fd, 0, 1) });
    }

    // 3. Creating with a mode: the umask removes bits.
    {
        try say("3. mode and umask\n", .{});
        const p = try std.fmt.allocPrintSentinel(arena, "{s}/created", .{dir}, 0);
        const fd = try sys.open(p, .{ .ACCMODE = .WRONLY, .CREAT = true, .EXCL = true }, 0o666);
        sys.close(fd);
        const st = try sys.statx(sys.cwd, p, true);
        try say("   open(O_CREAT, 0666) with umask 022 gives mode {o}\n", .{st.mode & 0o7777});
        if (sys.open(p, .{ .ACCMODE = .WRONLY, .CREAT = true, .EXCL = true }, 0o666)) |fd2| sys.close(fd2) else |e| try say("   the same open again with O_EXCL fails: {s}\n", .{@errorName(e)});
        try sys.unlink(p);
    }

    // 4. A file with no name: unlink while open.
    {
        try say("4. unlink while open\n", .{});
        const p = try std.fmt.allocPrintSentinel(arena, "{s}/ghost", .{dir}, 0);
        const fd = try sys.open(p, .{ .ACCMODE = .RDWR, .CREAT = true, .EXCL = true }, 0o600);
        defer sys.close(fd);
        try sys.writeAll(fd, "still here");
        try sys.unlink(p);
        const st = try sys.fstatx(fd);
        var back: [16]u8 = undefined;
        const n = try sys.pread(fd, &back, 0);
        try say("   after unlink: nlink={d}, read back \"{s}\"; the name is gone: ", .{ st.nlink, back[0..n] });
        if (sys.statx(sys.cwd, p, true)) |_| try say("still found\n", .{}) else |e| try say("{s}\n", .{@errorName(e)});
        const link = try std.fmt.allocPrintSentinel(arena, "/proc/self/fd/{d}", .{fd}, 0);
        var tbuf: [256]u8 = undefined;
        const target = try sys.readlink(link, &tbuf);
        try say("   /proc/self/fd/N ends with \"{s}\"\n", .{target[target.len - 10 ..]});
    }

    // 5. A hole: size and blocks.
    {
        try say("5. a sparse file\n", .{});
        const p = try std.fmt.allocPrintSentinel(arena, "{s}/sparse", .{dir}, 0);
        const fd = try sys.open(p, .{ .ACCMODE = .RDWR, .CREAT = true, .TRUNC = true }, 0o600);
        defer sys.close(fd);
        try sys.ftruncate(fd, 1 << 20);
        try sys.pwriteAll(fd, "x", (1 << 20) - 1);
        const st = try sys.fstatx(fd);
        try say("   size {d} bytes; 512-byte blocks allocated: {s}\n", .{ st.size, if (st.blocks < 64) "far fewer than 2048" else "about 2048 (this filesystem does not make holes)" });
        try sys.unlink(p);
    }

    // 6. /proc says size 0 and then returns bytes.
    {
        try say("6. a virtual file\n", .{});
        const st = try sys.statx(sys.cwd, "/proc/self/status", true);
        const text = try sys.readFileAlloc(init.gpa, "/proc/self/status", 1 << 16);
        defer init.gpa.free(text);
        try say("   /proc/self/status: st_size = {d}, bytes read = {s}\n", .{ st.size, if (text.len > 100) "more than 100" else "few" });
    }

    // 7. A directory descriptor outlives a rename of the directory.
    {
        try say("7. a directory descriptor\n", .{});
        const d1 = try std.fmt.allocPrintSentinel(arena, "{s}/d1", .{dir}, 0);
        const d2 = try std.fmt.allocPrintSentinel(arena, "{s}/d2", .{dir}, 0);
        try sys.mkdir(d1, 0o755);
        const dfd = try sys.openDir(d1);
        defer sys.close(dfd);
        _ = try sys.check(linux.rename(d1.ptr, d2.ptr));
        const fd = try sys.openat(dfd, "inside", .{ .ACCMODE = .WRONLY, .CREAT = true }, 0o644);
        sys.close(fd);
        const via_new = try std.fmt.allocPrintSentinel(arena, "{s}/inside", .{d2}, 0);
        const st = try sys.statx(sys.cwd, via_new, true);
        try say("   created \"inside\" through the old descriptor after the rename; it is in d2: {s}\n", .{if (st.size == 0) "yes" else "?"});
        try sys.unlink(via_new);
        try sys.rmdir(d2);
    }

    try sys.unlink(file);
    try sys.rmdir(dir);
}
