// Independent challenge: print the size of a file in bytes by READING it, using fewer than 64 system calls on a 1 MiB file.
// (The naive loop that reads one byte at a time makes about a million.)  usage: bytecount FILE
const std = @import("std");
const linux = std.os.linux;

pub fn main(init: std.process.Init) !void {
    var it = std.process.Args.Iterator.init(init.minimal.args);
    _ = it.next();
    const path = it.next() orelse return error.Usage;
    var pathz: [4096:0]u8 = undefined;
    @memcpy(pathz[0..path.len], path);
    pathz[path.len] = 0;
    const rc = linux.open(&pathz, .{ .ACCMODE = .RDONLY }, 0);
    if (linux.errno(rc) != .SUCCESS) return error.OpenFailed;
    const fd: i32 = @intCast(rc);
    defer _ = linux.close(fd);
    var buf: [64 * 1024]u8 = undefined; // 64 KiB: 16 reads for 1 MiB
    var total: usize = 0;
    while (true) {
        const n = linux.read(fd, &buf, buf.len);
        if (linux.errno(n) != .SUCCESS) return error.ReadFailed;
        if (n == 0) break;
        total += n;
    }
    var out: [64]u8 = undefined;
    var w = std.Io.File.stdout().writer(init.io, &out);
    try w.interface.print("{d}\n", .{total});
    try w.interface.flush();
}
