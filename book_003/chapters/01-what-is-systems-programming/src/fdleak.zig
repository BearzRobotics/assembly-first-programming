// Resource management: open files without closing them until the kernel says no.
// The limit is the process's RLIMIT_NOFILE ("ulimit -n"); this program reports how many opens succeeded.
const std = @import("std");
const linux = std.os.linux;

pub fn main(init: std.process.Init) !void {
    var count: usize = 0;
    const err = while (true) {
        const rc = linux.open("/dev/null", .{ .ACCMODE = .RDONLY }, 0);
        switch (linux.errno(rc)) {
            .SUCCESS => count += 1, // we never close it: this is the leak
            else => |e| break e,
        }
    };
    var buf: [128]u8 = undefined;
    var w = std.Io.File.stdout().writer(init.io, &buf);
    try w.interface.print("opened {d} files, then {s}\n", .{ count, @tagName(err) });
    try w.interface.flush();
}
