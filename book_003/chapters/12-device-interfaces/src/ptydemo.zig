//! ptydemo: a pseudo-terminal, the device pair that terminal emulators and ssh use. Opening /dev/ptmx makes a master; ioctls
//! unlock and name the slave; the kernel's line discipline sits between them (echo, line editing, \n -> \r\n).
const std = @import("std");
const sys = @import("sys");
const linux = std.os.linux;

const TIOCGPTN: u32 = 0x80045430; // _IOR('T', 0x30, unsigned int): which /dev/pts/N is the slave
const TIOCSPTLCK: u32 = 0x40045431; // _IOW('T', 0x31, int): lock (1) or unlock (0) the slave
const TCGETS: u32 = 0x5401;
const TCSETS: u32 = 0x5402;
const TIOCGWINSZ: u32 = 0x5413;
const TIOCSWINSZ: u32 = 0x5414;
const Winsize = extern struct { row: u16, col: u16, xpixel: u16, ypixel: u16 };

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const arena = init.arena.allocator();
    var obuf: [4096]u8 = undefined;
    var w = std.Io.File.stdout().writer(io, &obuf);
    const out = &w.interface;
    defer out.flush() catch {};

    const master = try sys.open("/dev/ptmx", .{ .ACCMODE = .RDWR, .NOCTTY = true, .CLOEXEC = true }, 0);
    defer sys.close(master);
    var n: c_uint = 0;
    _ = try sys.ioctl(master, TIOCGPTN, @intFromPtr(&n));
    var unlock: c_int = 0;
    _ = try sys.ioctl(master, TIOCSPTLCK, @intFromPtr(&unlock));
    const slave_path = try std.fmt.allocPrintSentinel(arena, "/dev/pts/{d}", .{n}, 0);
    const slave = try sys.open(slave_path, .{ .ACCMODE = .RDWR, .NOCTTY = true, .CLOEXEC = true }, 0);
    defer sys.close(slave);
    const st = try sys.fstatx(slave);
    try out.print("the slave is /dev/pts/N: a character device, major {d}\n", .{st.rdev_major});

    // window size: set on one side, read on the other
    var ws: Winsize = .{ .row = 24, .col = 80, .xpixel = 0, .ypixel = 0 };
    _ = try sys.ioctl(master, TIOCSWINSZ, @intFromPtr(&ws));
    var back: Winsize = undefined;
    _ = try sys.ioctl(slave, TIOCGWINSZ, @intFromPtr(&back));
    try out.print("window size set on the master, read on the slave: {d} rows x {d} columns\n", .{ back.row, back.col });

    // the line discipline: the master writes "hi\n"; the slave reads it only as a whole line; the master also sees the echo
    _ = try sys.write(master, "hi\n");
    var b: [64]u8 = undefined;
    const got = try sys.read(slave, &b);
    try out.print("slave read {d} bytes: \"hi\\n\"\n", .{got});
    var e: [64]u8 = undefined;
    const echoed = try sys.read(master, &e);
    try out.print("master read {d} bytes of echo: ", .{echoed});
    for (e[0..echoed]) |c| switch (c) {
        '\r' => try out.print("\\r", .{}),
        '\n' => try out.print("\\n", .{}),
        else => try out.print("{c}", .{c}),
    };
    try out.print("\n", .{});

    // turn the echo off through termios (c_lflag is the fourth 32-bit word of struct termios)
    var tio: [60]u8 align(4) = undefined;
    _ = try sys.ioctl(slave, TCGETS, @intFromPtr(&tio));
    const lflag_off = 12;
    const ECHO: u32 = 0o10;
    var lflag = std.mem.readInt(u32, tio[lflag_off..][0..4], .little);
    try out.print("ECHO is {s} by default\n", .{if (lflag & ECHO != 0) "on" else "off"});
    lflag &= ~ECHO;
    std.mem.writeInt(u32, tio[lflag_off..][0..4], lflag, .little);
    _ = try sys.ioctl(slave, TCSETS, @intFromPtr(&tio));
    _ = try sys.write(master, "again\n");
    const got2 = try sys.read(slave, &b);
    // nothing is echoed now: ask the master for what is readable without blocking
    var avail: c_int = -1;
    _ = try sys.ioctl(master, 0x541b, @intFromPtr(&avail)); // FIONREAD
    try out.print("with ECHO off the slave still reads {d} bytes, and the master has {d} bytes of echo waiting\n", .{ got2, avail });
}
