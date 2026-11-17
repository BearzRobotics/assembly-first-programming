//! Documentation exercise. fork(2) says: "The child's set of pending signals is initially empty" and that the child
//! inherits a copy of the parent's signal mask. Verify both with /proc/self/status.
const std = @import("std");
const linux = std.os.linux;

fn field(name: []const u8) u64 {
    var buf: [4096]u8 = undefined;
    const fd: i32 = @intCast(linux.openat(linux.AT.FDCWD, "/proc/self/status", .{ .ACCMODE = .RDONLY }, 0));
    const n = linux.read(fd, &buf, buf.len);
    _ = linux.close(fd);
    var lines = std.mem.splitScalar(u8, buf[0..n], '\n');
    while (lines.next()) |l| if (std.mem.startsWith(u8, l, name) and l[name.len] == ':')
        return std.fmt.parseInt(u64, std.mem.trim(u8, l[name.len + 1 ..], " \t"), 16) catch 0;
    return 0;
}

pub fn main(init: std.process.Init) !void {
    var obuf: [1024]u8 = undefined;
    var ow = std.Io.File.stdout().writer(init.io, &obuf);
    const out = &ow.interface;
    defer out.flush() catch {};

    var set = linux.sigemptyset();
    linux.sigaddset(&set, .USR1);
    _ = linux.sigprocmask(linux.SIG.BLOCK, &set, null);
    _ = linux.kill(linux.getpid(), .USR1); // blocked, so it stays pending
    const bit: u64 = 1 << (@intFromEnum(linux.SIG.USR1) - 1);

    const pid: i32 = @intCast(linux.fork());
    if (pid == 0) {
        // child: print its view, then exit (a pipe is not needed: the output goes straight to the shared stdout)
        var b: [128]u8 = undefined;
        const s = std.fmt.bufPrint(&b, "child:  pending={} blocked={}\n", .{ field("ShdPnd") & bit != 0, field("SigBlk") & bit != 0 }) catch unreachable;
        _ = linux.write(1, s.ptr, s.len);
        linux.exit_group(0);
    }
    var st: i32 = 0;
    _ = linux.wait4(pid, &st, 0, null);
    try out.print("parent: pending={} blocked={}\n", .{ field("ShdPnd") & bit != 0, field("SigBlk") & bit != 0 });
}
