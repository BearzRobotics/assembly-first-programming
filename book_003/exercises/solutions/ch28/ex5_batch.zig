//! Exercise 5: 100,000 lines of 10 bytes through a buffer of a chosen size. How many write() calls does it take?
//! The count is ceil(100000 / floor(size / 10)) for size >= 10, and 100000 for smaller buffers (the line goes out alone).
const std = @import("std");
const linux = std.os.linux;

const lines = 100_000;
const line_len = 10;

fn writeFd(fd: i32, bytes: []const u8) void {
    var off: usize = 0;
    while (off < bytes.len) {
        const rc = linux.write(fd, bytes.ptr + off, bytes.len - off);
        if (linux.errno(rc) != .SUCCESS) return;
        off += rc;
    }
}

pub fn main(init: std.process.Init) !void {
    var it = init.minimal.args.iterate();
    _ = it.next();
    const size = try std.fmt.parseInt(usize, it.next().?, 10);
    const fd: i32 = @intCast(linux.open("/dev/null", .{ .ACCMODE = .WRONLY }, 0));
    var buf: [65536]u8 = undefined;
    var used: usize = 0;
    var l: [line_len]u8 = undefined;
    for (0..lines) |i| {
        _ = std.fmt.bufPrint(&l, "{d:>9}\n", .{i}) catch unreachable;
        if (size < line_len) {
            writeFd(fd, &l);
            continue;
        }
        if (used + line_len > size) {
            writeFd(fd, buf[0..used]);
            used = 0;
        }
        @memcpy(buf[used..][0..line_len], &l);
        used += line_len;
    }
    if (used > 0) writeFd(fd, buf[0..used]);
}
