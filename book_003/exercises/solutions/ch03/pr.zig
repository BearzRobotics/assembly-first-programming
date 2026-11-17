//! pr.zig: print through one write(2) call (format into a stack buffer first). Same helper as Chapter 2, without sys.zig.
const std = @import("std");

pub fn print(comptime fmt: []const u8, args: anytype) void {
    var buf: [2048]u8 = undefined;
    const s = std.fmt.bufPrint(&buf, fmt, args) catch buf[0..];
    var done: usize = 0;
    while (done < s.len) {
        const n = std.os.linux.write(1, s[done..].ptr, s.len - done);
        if (std.os.linux.errno(n) != .SUCCESS) return;
        done += n;
    }
}
