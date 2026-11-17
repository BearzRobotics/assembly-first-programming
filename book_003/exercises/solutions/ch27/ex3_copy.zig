//! Exercise 3: copy standard input to standard output without losing a byte, even when standard output is a
//! non-blocking pipe (then write() returns short counts and EAGAIN). Used as: producer | ex3_copy | consumer.
const std = @import("std");
const linux = std.os.linux;
const lib = @import("lib");
const sys = lib.sys;

fn writeAllPatient(fd: sys.Fd, bytes: []const u8) sys.Error!void {
    var off: usize = 0;
    while (off < bytes.len) {
        off += sys.write(fd, bytes[off..]) catch |e| switch (e) {
            error.Interrupted => continue,
            error.WouldBlock => { // the pipe is full: wait until it can take more
                var p = [_]linux.pollfd{.{ .fd = fd, .events = linux.POLL.OUT, .revents = 0 }};
                _ = linux.poll(&p, 1, -1);
                continue;
            },
            else => return e,
        };
    }
}

/// The control: one write() per read(), no retry. On a non-blocking pipe it loses data or fails.
fn writeOnce(fd: sys.Fd, bytes: []const u8) sys.Error!void {
    _ = try sys.write(fd, bytes);
}

pub fn main(init: std.process.Init) !void {
    var it = init.minimal.args.iterate();
    _ = it.next();
    const naive = if (it.next()) |a| std.mem.eql(u8, a, "naive") else false;
    var buf: [65536]u8 = undefined;
    while (true) {
        const n = sys.read(0, &buf) catch |e| switch (e) {
            error.Interrupted => continue,
            else => return e,
        };
        if (n == 0) break;
        if (naive) try writeOnce(1, buf[0..n]) else try writeAllPatient(1, buf[0..n]);
    }
}
