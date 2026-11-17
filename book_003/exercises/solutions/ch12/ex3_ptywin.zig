//! Exercise 3: set a pseudo-terminal's window size to 30 rows x 100 columns on the master, read it on the slave, and print it.
const std = @import("std");
const sys = @import("sys");

const Winsize = extern struct { row: u16, col: u16, xpixel: u16, ypixel: u16 };

pub fn main(init: std.process.Init) !void {
    var buf: [256]u8 = undefined;
    var w = std.Io.File.stdout().writer(init.io, &buf);
    const out = &w.interface;
    defer out.flush() catch {};
    const master = try sys.open("/dev/ptmx", .{ .ACCMODE = .RDWR, .NOCTTY = true }, 0);
    defer sys.close(master);
    var n: c_uint = 0;
    _ = try sys.ioctl(master, 0x80045430, @intFromPtr(&n)); // TIOCGPTN
    var unlock: c_int = 0;
    _ = try sys.ioctl(master, 0x40045431, @intFromPtr(&unlock)); // TIOCSPTLCK
    const path = try std.fmt.allocPrintSentinel(init.arena.allocator(), "/dev/pts/{d}", .{n}, 0);
    const slave = try sys.open(path, .{ .ACCMODE = .RDWR, .NOCTTY = true }, 0);
    defer sys.close(slave);
    var ws: Winsize = .{ .row = 30, .col = 100, .xpixel = 0, .ypixel = 0 };
    _ = try sys.ioctl(master, 0x5414, @intFromPtr(&ws)); // TIOCSWINSZ
    var back: Winsize = undefined;
    _ = try sys.ioctl(slave, 0x5413, @intFromPtr(&back)); // TIOCGWINSZ
    try out.print("{d}x{d}\n", .{ back.row, back.col });
}
