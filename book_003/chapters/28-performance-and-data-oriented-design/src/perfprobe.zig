//! Lab 7: what the hardware counters say, if this machine lets us read them. `perf` itself, and the system call
//! behind it (perf_event_open), are subject to /proc/sys/kernel/perf_event_paranoid.
const std = @import("std");
const linux = std.os.linux;
const Writer = std.Io.Writer;

noinline fn loop(n: u64) u64 {
    var x: u64 = 1;
    for (0..n) |i| x = x *% 6364136223846793005 +% i;
    return x;
}

pub fn run(w: *Writer) !void {
    var buf: [16]u8 = undefined;
    const fd0 = linux.open("/proc/sys/kernel/perf_event_paranoid", .{ .ACCMODE = .RDONLY }, 0);
    var level: []const u8 = "unknown";
    if (linux.errno(fd0) == .SUCCESS) {
        const n = linux.read(@intCast(fd0), &buf, buf.len);
        if (linux.errno(n) == .SUCCESS) level = std.mem.trim(u8, buf[0..n], " \n");
        _ = linux.close(@intCast(fd0));
    }
    try w.print("perf_event_paranoid = {s}\n", .{level});

    var attr: linux.perf_event_attr = .{};
    attr.type = .HARDWARE;
    attr.config = @intFromEnum(linux.PERF.COUNT.HW.INSTRUCTIONS);
    attr.flags.disabled = true;
    attr.flags.exclude_kernel = true;
    attr.flags.exclude_hv = true;
    const rc = linux.perf_event_open(&attr, 0, -1, -1, 0);
    switch (linux.errno(rc)) {
        .SUCCESS => {
            const fd: i32 = @intCast(rc);
            defer _ = linux.close(fd);
            _ = linux.ioctl(fd, linux.PERF.EVENT_IOC.RESET, 0);
            _ = linux.ioctl(fd, linux.PERF.EVENT_IOC.ENABLE, 0);
            std.mem.doNotOptimizeAway(loop(1_000_000));
            _ = linux.ioctl(fd, linux.PERF.EVENT_IOC.DISABLE, 0);
            var count: u64 = 0;
            _ = linux.read(fd, std.mem.asBytes(&count), 8);
            try w.print("perf_event_open works: {d} user instructions for a loop of 1,000,000 iterations\n", .{count});
        },
        else => |e| try w.print("perf_event_open(instructions): {s}: the counters are not available to this user\n", .{@tagName(e)}),
    }
}
