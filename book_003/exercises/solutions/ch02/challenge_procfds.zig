// Independent challenge: procfds PID  - report a running process's name and how many descriptors it has open, using only /proc.
const std = @import("std");
const linux = std.os.linux;
const sys = @import("sys");
const pr = @import("pr.zig");

pub fn main(init: std.process.Init) !void {
    var it = std.process.Args.Iterator.init(init.minimal.args);
    _ = it.next();
    const pid = it.next() orelse return error.Usage;
    var path: [64]u8 = undefined;

    const sp = try std.fmt.bufPrint(&path, "/proc/{s}/status\x00", .{pid});
    const sfd = try sys.open(@ptrCast(sp.ptr), .{ .ACCMODE = .RDONLY }, 0);
    var sbuf: [4096]u8 = undefined;
    const sn = try sys.read(sfd, &sbuf);
    sys.close(sfd);
    var name: []const u8 = "?";
    var lines = std.mem.splitScalar(u8, sbuf[0..sn], '\n');
    while (lines.next()) |l| if (std.mem.startsWith(u8, l, "Name:\t")) {
        name = l[6..];
    };

    const dp = try std.fmt.bufPrint(&path, "/proc/{s}/fd\x00", .{pid});
    const dfd = try sys.open(@ptrCast(dp.ptr), .{ .ACCMODE = .RDONLY, .DIRECTORY = true }, 0);
    defer sys.close(dfd);
    var dbuf: [4096]u8 align(8) = undefined;
    var count: usize = 0;
    while (true) {
        const got = try sys.check(linux.getdents64(dfd, &dbuf, dbuf.len));
        if (got == 0) break;
        var off: usize = 0;
        while (off < got) {
            const d: *align(1) const linux.dirent64 = @ptrCast(&dbuf[off]);
            const entry = @as([*:0]const u8, @ptrCast(&dbuf[off + @offsetOf(linux.dirent64, "name")]));
            const nm = std.mem.span(entry);
            if (!std.mem.eql(u8, nm, ".") and !std.mem.eql(u8, nm, "..")) count += 1;
            off += d.reclen;
        }
    }
    pr.print("{s}: {d} open descriptors\n", .{ name, count });
}
