//! A named pipe (FIFO): a pipe with a name in the file system, so unrelated processes can use it.
//! `fifo PATH`: create it, fork a writer, read what the writer sends, remove it.
//! open(2) on a FIFO blocks until the other end is opened too (unless O_NONBLOCK): the child's open waits for us.
const std = @import("std");
const sys = @import("sys.zig");
const linux = sys.linux;

pub fn main(init: std.process.Init) !void {
    var it = init.minimal.args.iterate();
    _ = it.next();
    const path = it.next() orelse sys.exit(2);
    _ = try sys.check(linux.mknod(path.ptr, linux.S.IFIFO | 0o600, 0));
    defer _ = linux.unlink(path.ptr);
    const pid = try sys.fork();
    if (pid == 0) {
        const fd: i32 = @intCast(sys.check(linux.open(path.ptr, .{ .ACCMODE = .WRONLY }, 0)) catch sys.exit(1));
        _ = sys.write(fd, "message through a FIFO") catch sys.exit(1);
        sys.close(fd);
        sys.exit(0);
    }
    sys.sleepMs(100); // the writer is already blocked in open: nothing happens until a reader appears
    const fd: i32 = @intCast(try sys.check(linux.open(path.ptr, .{ .ACCMODE = .RDONLY }, 0)));
    var buf: [64]u8 = undefined;
    var total: usize = 0;
    while (true) {
        const n = try sys.read(fd, buf[total..]);
        if (n == 0) break;
        total += n;
    }
    sys.close(fd);
    _ = try sys.waitFor(pid);
    sys.print("read {d} bytes: {s}\n", .{ total, buf[0..total] });
}
