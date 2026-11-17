// Documentation exercise: pipe(7) says the default capacity is 16 pages (65,536 bytes). Ask the kernel (F_GETPIPE_SZ), then fill a
// non-blocking pipe until write fails with EAGAIN and count the bytes it accepted.
const std = @import("std");
const linux = std.os.linux;
const sys = @import("sys");
const pr = @import("pr.zig");

pub fn main() !void {
    const p = try sys.pipe(.{ .NONBLOCK = true });
    const reported = try sys.check(linux.fcntl(p[1], linux.F.GETPIPE_SZ, 0));
    var total: usize = 0;
    var chunk: [512]u8 = @splat('x');
    while (true) {
        const n = sys.write(p[1], &chunk) catch |e| {
            pr.print("F_GETPIPE_SZ = {d}; bytes accepted before {s}: {d}\n", .{ reported, @errorName(e), total });
            return;
        };
        total += n;
    }
}
