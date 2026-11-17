// Exercise 3: the leak fixed. Open and close /dev/null 100,000 times; the descriptor limit is never reached.
const std = @import("std");
const linux = std.os.linux;

pub fn main(init: std.process.Init) !void {
    var n: usize = 0;
    while (n < 100_000) : (n += 1) {
        const rc = linux.open("/dev/null", .{ .ACCMODE = .RDONLY }, 0);
        if (linux.errno(rc) != .SUCCESS) return error.OpenFailed;
        defer _ = linux.close(@intCast(rc)); // released at the end of every iteration
    }
    var buf: [64]u8 = undefined;
    var w = std.Io.File.stdout().writer(init.io, &buf);
    try w.interface.print("opened and closed {d} files\n", .{n});
    try w.interface.flush();
}
