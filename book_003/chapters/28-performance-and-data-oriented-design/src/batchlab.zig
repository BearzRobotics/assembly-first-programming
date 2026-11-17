//! Lab 5: one system call per line, or one per thousand. `perflab batch MODE` writes 100,000 lines of 10 bytes
//! (1,000,000 bytes) to /dev/null in different ways; `strace` counts the write calls.
const std = @import("std");
const linux = std.os.linux;
const bench = @import("bench.zig");
const Writer = std.Io.Writer;

pub const lines = 100_000;
pub const line_len = 10;

fn writeFd(fd: i32, bytes: []const u8) void {
    var off: usize = 0;
    while (off < bytes.len) {
        const rc = linux.write(fd, bytes.ptr + off, bytes.len - off);
        if (linux.errno(rc) != .SUCCESS) return;
        off += rc;
    }
}

const Mode = enum { unbuffered, buf4k, buf64k, writev };

fn fill(buf: *[line_len]u8, i: usize) void {
    _ = std.fmt.bufPrint(buf, "{d:>9}\n", .{i % 1_000_000_000}) catch unreachable;
}

fn doUnbuffered(fd: i32) void {
    var l: [line_len]u8 = undefined;
    for (0..lines) |i| {
        fill(&l, i);
        writeFd(fd, &l);
    }
}

fn doBuffered(fd: i32, comptime size: usize) void {
    var buf: [size]u8 = undefined;
    var used: usize = 0;
    var l: [line_len]u8 = undefined;
    for (0..lines) |i| {
        fill(&l, i);
        if (used + line_len > size) {
            writeFd(fd, buf[0..used]);
            used = 0;
        }
        @memcpy(buf[used..][0..line_len], &l);
        used += line_len;
    }
    writeFd(fd, buf[0..used]);
}

var storage: [lines][line_len]u8 = undefined;

fn doWritev(fd: i32) void {
    for (0..lines) |i| fill(&storage[i], i);
    var iov: [1024]std.posix.iovec_const = undefined;
    var i: usize = 0;
    while (i < lines) {
        const n = @min(1024, lines - i);
        for (0..n) |k| iov[k] = .{ .base = &storage[i + k], .len = line_len };
        _ = linux.writev(fd, &iov, n);
        i += n;
    }
}

const Ctx = struct { mode: Mode, fd: i32 };

fn job(c: Ctx) void {
    switch (c.mode) {
        .unbuffered => doUnbuffered(c.fd),
        .buf4k => doBuffered(c.fd, 4096),
        .buf64k => doBuffered(c.fd, 65536),
        .writev => doWritev(c.fd),
    }
}

pub fn run(w: *Writer, args: []const []const u8) !void {
    const fd: i32 = @intCast(linux.open("/dev/null", .{ .ACCMODE = .WRONLY }, 0));
    defer _ = linux.close(fd);
    if (args.len >= 1) { // one mode, once: this is what strace counts
        const mode = std.meta.stringToEnum(Mode, args[0]) orelse return error.UnknownMode;
        job(.{ .mode = mode, .fd = fd });
        try w.print("{s}: wrote {d} bytes\n", .{ args[0], lines * line_len });
        return;
    }
    // all modes, timed (ratios are what to read: the numbers are one run)
    const modes = [_]Mode{ .unbuffered, .buf4k, .buf64k, .writev };
    var t: [4]bench.Stats = undefined;
    for (modes, 0..) |m, i| t[i] = bench.measure(5, Ctx{ .mode = m, .fd = fd }, job);
    for (modes, 0..) |m, i| try w.print("{s:<10} {d:>6} us (min of 5, one run)\n", .{ @tagName(m), t[i].min / 1000 });
    try w.print("one write per line is at least 3x slower than a 4 KiB buffer: {}\n", .{bench.ratio(t[0], t[1]) >= 3});
}
