//! Pipes: a byte channel between related processes. Five small experiments.
const std = @import("std");
const sys = @import("sys.zig");
const linux = sys.linux;

const F_GETPIPE_SZ = 1032;

/// A parent writes, a forked child reads until end of file.
fn basic() !void {
    const fds = try sys.pipe();
    const pid = try sys.fork();
    if (pid == 0) {
        sys.close(fds[1]); // the child must close the write end it does not use: see `stray` below
        var buf: [64]u8 = undefined;
        var total: usize = 0;
        while (true) {
            const n = sys.read(fds[0], buf[total..]) catch sys.exit(1);
            if (n == 0) break; // every write end is closed: end of file
            total += n;
        }
        sys.print("child read {d} bytes: {s}\n", .{ total, buf[0..total] });
        sys.exit(0);
    }
    sys.close(fds[0]);
    _ = try sys.write(fds[1], "hello through a pipe");
    sys.close(fds[1]);
    const st = try sys.waitFor(pid);
    sys.print("child exit status {d}\n", .{sys.exitCode(st).?});
}

/// How much does a pipe hold, and what does a non-blocking writer see when it is full?
fn capacity() !void {
    var fds: [2]i32 = undefined;
    _ = try sys.check(linux.pipe2(&fds, .{ .NONBLOCK = true, .CLOEXEC = true }));
    const size = try sys.check(linux.fcntl(fds[1], F_GETPIPE_SZ, 0));
    sys.print("pipe capacity: {d} bytes\n", .{size});
    var chunk: [4096]u8 = @splat('x');
    var total: usize = 0;
    while (true) {
        const n = sys.write(fds[1], &chunk) catch |e| switch (e) {
            error.WouldBlock => break,
            else => return e,
        };
        total += n;
    }
    sys.print("filled with 4096-byte writes until EAGAIN: {d} bytes\n", .{total});
    sys.close(fds[0]);
    sys.close(fds[1]);
}

/// End of file arrives only when EVERY write end is closed.
fn stray() !void {
    const fds = try sys.pipe();
    sys.print("write end open:   reader readable within 100 ms? {}\n", .{try sys.pollIn(fds[0], 100)});
    sys.close(fds[1]);
    var buf: [8]u8 = undefined;
    sys.print("write end closed: reader readable? {}, read returns {d}\n", .{ try sys.pollIn(fds[0], 100), try sys.read(fds[0], &buf) });
    sys.close(fds[0]);
}

/// Writing to a pipe nobody reads: SIGPIPE, or EPIPE if the signal is ignored.
fn epipe() !void {
    const ign: linux.Sigaction = .{ .handler = .{ .handler = linux.SIG.IGN }, .mask = linux.sigemptyset(), .flags = 0 };
    _ = linux.sigaction(.PIPE, &ign, null);
    const fds = try sys.pipe();
    sys.close(fds[0]);
    if (sys.write(fds[1], "x")) |_| {
        sys.print("write to a pipe with no reader: ok?!\n", .{});
    } else |e| sys.print("write to a pipe with no reader: {s} ({s})\n", .{ @errorName(e), sys.errName() });
    sys.close(fds[1]);
}

pub fn main() !void {
    try basic();
    try capacity();
    try stray();
    try epipe();
}
