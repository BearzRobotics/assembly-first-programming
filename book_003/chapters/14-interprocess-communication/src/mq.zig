//! POSIX message queues: a kernel queue of whole messages, each with a priority. Zig 0.17.1's standard library has no
//! wrapper for them, so this file calls the system calls directly (mq_open, mq_timedsend, mq_timedreceive,
//! mq_getsetattr, mq_unlink). The kernel takes the name WITHOUT the leading '/' that the C library's mq_open requires.
const std = @import("std");
const sys = @import("sys.zig");
const linux = sys.linux;

const Attr = extern struct { flags: i64 = 0, maxmsg: i64, msgsize: i64, curmsgs: i64 = 0, reserved: [4]i64 = @splat(0) };

fn open(name: [*:0]const u8, flags: u32, attr: *const Attr) !i32 {
    return @intCast(try sys.check(linux.syscall4(.mq_open, @intFromPtr(name), flags, 0o600, @intFromPtr(attr))));
}

fn send(q: i32, msg: []const u8, prio: u32) !void {
    _ = try sys.check(linux.syscall5(.mq_timedsend, @as(usize, @intCast(q)), @intFromPtr(msg.ptr), msg.len, prio, 0));
}

fn recv(q: i32, buf: []u8, prio: *u32) !usize {
    return sys.check(linux.syscall5(.mq_timedreceive, @as(usize, @intCast(q)), @intFromPtr(buf.ptr), buf.len, @intFromPtr(prio), 0));
}

fn curmsgs(q: i32) !i64 {
    var a: Attr = undefined;
    _ = try sys.check(linux.syscall3(.mq_getsetattr, @as(usize, @intCast(q)), 0, @intFromPtr(&a)));
    return a.curmsgs;
}

pub fn main() !void {
    const name = "book3-ch14-queue";
    _ = linux.syscall1(.mq_unlink, @intFromPtr(name)); // a leftover from a crashed run
    const attr: Attr = .{ .maxmsg = 4, .msgsize = 64 };
    const q = try open(name, @bitCast(linux.O{ .ACCMODE = .RDWR, .CREAT = true, .NONBLOCK = true }), &attr);
    defer _ = linux.syscall1(.mq_unlink, @intFromPtr(name)); // the queue lives in the kernel until it is unlinked

    // 1. messages come out by priority, not by arrival, and each one is a whole message
    try send(q, "low", 1);
    try send(q, "high", 9);
    try send(q, "middle", 5);
    sys.print("queued: {d}\n", .{try curmsgs(q)});
    var buf: [64]u8 = undefined; // must be at least the queue's msgsize, or the receive fails with EMSGSIZE
    for (0..3) |_| {
        var prio: u32 = 0;
        const n = try recv(q, &buf, &prio);
        sys.print("received '{s}' (priority {d})\n", .{ buf[0..n], prio });
    }

    // 2. the queue is bounded: with O_NONBLOCK a full queue says EAGAIN (without it, send would wait)
    var sent: u32 = 0;
    while (true) : (sent += 1) {
        send(q, "x", 0) catch |e| {
            sys.print("send number {d}: {s}\n", .{ sent + 1, @errorName(e) });
            break;
        };
    }

    // 3. a receive buffer smaller than msgsize is an error, not a truncation
    var small: [8]u8 = undefined;
    var p: u32 = 0;
    if (recv(q, &small, &p)) |_| {
        sys.print("small buffer: ok?!\n", .{});
    } else |e| sys.print("receive with an 8-byte buffer: {s} ({s})\n", .{ @errorName(e), sys.errName() });

    // 4. another process uses the queue by name
    const pid = try sys.fork();
    if (pid == 0) {
        const q2 = open(name, @bitCast(linux.O{ .ACCMODE = .RDWR }), &attr) catch sys.exit(1);
        var pr: u32 = 0;
        const n = recv(q2, &buf, &pr) catch sys.exit(1);
        sys.print("child opened the queue by name and received {d} byte(s)\n", .{n});
        sys.exit(0);
    }
    _ = try sys.waitFor(pid);
}
