//! chardev: what the five classic character devices do, as seen through read(2) and write(2).
const std = @import("std");
const sys = @import("sys");
const linux = std.os.linux;

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    var obuf: [4096]u8 = undefined;
    var w = std.Io.File.stdout().writer(io, &obuf);
    const out = &w.interface;
    defer out.flush() catch {};

    // /dev/null
    {
        const fd = try sys.open("/dev/null", .{ .ACCMODE = .RDWR }, 0);
        defer sys.close(fd);
        var b: [64]u8 = undefined;
        var junk: [100]u8 = @splat(0x5a);
        const wrote = try sys.write(fd, &junk);
        const got = try sys.read(fd, &b);
        try out.print("/dev/null: write of 100 bytes returns {d}; read returns {d} (end of file)\n", .{ wrote, got });
        try out.print("/dev/null: lseek to 12345 returns {d}\n", .{try sys.lseek(fd, 12345, 0)});
    }
    // /dev/zero
    {
        const fd = try sys.open("/dev/zero", .{ .ACCMODE = .RDONLY }, 0);
        defer sys.close(fd);
        var b: [4096]u8 = undefined;
        @memset(&b, 0xff);
        const got = try sys.read(fd, &b);
        try out.print("/dev/zero: read of 4096 bytes returns {d}, all zero: {s}\n", .{ got, if (std.mem.allEqual(u8, b[0..got], 0)) "yes" else "no" });
    }
    // /dev/full
    {
        const fd = try sys.open("/dev/full", .{ .ACCMODE = .RDWR }, 0);
        defer sys.close(fd);
        if (sys.write(fd, "x")) |n| try out.print("/dev/full: write returned {d}\n", .{n}) else |e| try out.print("/dev/full: write fails with {s}\n", .{@errorName(e)});
        var b: [8]u8 = undefined;
        try out.print("/dev/full: read of 8 bytes returns {d} (it reads like /dev/zero)\n", .{try sys.read(fd, &b)});
    }
    // /dev/urandom and getrandom(2)
    {
        const fd = try sys.open("/dev/urandom", .{ .ACCMODE = .RDONLY }, 0);
        defer sys.close(fd);
        var a: [32]u8 = undefined;
        var b: [32]u8 = undefined;
        _ = try sys.read(fd, &a);
        _ = try sys.read(fd, &b);
        try out.print("/dev/urandom: two reads of 32 bytes differ: {s}\n", .{if (std.mem.eql(u8, &a, &b)) "no" else "yes"});
        var c: [32]u8 = undefined;
        const n = try sys.check(linux.getrandom(&c, c.len, 0));
        try out.print("getrandom(2): {d} bytes, no file descriptor needed\n", .{n});
    }
    // an ioctl that a character device does not understand
    {
        const fd = try sys.open("/dev/null", .{ .ACCMODE = .RDONLY }, 0);
        defer sys.close(fd);
        if (sys.ioctl(fd, 0x5413, 0)) |_| try out.print("TIOCGWINSZ on /dev/null: accepted\n", .{}) else |e| try out.print("TIOCGWINSZ on /dev/null: {s} (not a terminal)\n", .{@errorName(e)});
    }
}
