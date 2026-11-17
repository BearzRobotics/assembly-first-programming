// Documentation exercise: syscall(2) says the fourth system-call argument travels in r10, not rcx.
// pread64(fd, buf, count, offset) has FOUR arguments: read 1 byte at offset 3 of /etc/hostname-like file "data.txt".
const std = @import("std");

pub fn main(init: std.process.Init) !void {
    const path = "data.txt"; // created by check_ch01.py: "0123456789\n"
    var pathz: [32:0]u8 = undefined;
    @memcpy(pathz[0..path.len], path);
    pathz[path.len] = 0;
    const fd = std.os.linux.open(&pathz, .{ .ACCMODE = .RDONLY }, 0);
    var byte: [1]u8 = undefined;
    const got = asm volatile ("syscall"
        : [ret] "={rax}" (-> usize),
        : [number] "{rax}" (17), // pread64
          [a1] "{rdi}" (fd),
          [a2] "{rsi}" (&byte),
          [a3] "{rdx}" (1),
          [a4] "{r10}" (3), // the 4th argument: r10, as the manual says
        : .{ .rcx = true, .r11 = true, .memory = true });
    var buf: [64]u8 = undefined;
    var w = std.Io.File.stdout().writer(init.io, &buf);
    try w.interface.print("pread64 returned {d}, byte '{c}'\n", .{ got, byte[0] });
    try w.interface.flush();
}
