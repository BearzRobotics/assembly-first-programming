//! An LPQ server (see frame.zig): one thread, non-blocking sockets, epoll. `framed PORT [--max N]`.
//! Commands (first payload byte): E echo, U upper-case, S sum of the bytes (u32), C frames so far (u32), Q quit.
//! Replies: status byte 0 (ok) or 1 (error) followed by data. A frame longer than 1024 bytes closes the connection.
const std = @import("std");
const sys = @import("sys.zig");
const net = @import("net.zig");
const frame = @import("frame.zig");
const linux = sys.linux;

const Conn = struct {
    fd: i32 = -1,
    dec: frame.Decoder = .{},
    out: [4096]u8 = undefined,
    out_len: usize = 0,
    out_off: usize = 0,
    frames: u32 = 0,
    closing: bool = false,
};

const max_conns = 64;
const reply_room = 2 + 1 + frame.max_payload; // space one reply may need
var conns: [max_conns]Conn = @splat(.{});
var epfd: i32 = -1;
var closed_count: u32 = 0;

fn reply(c: *Conn, status: u8, data: []const u8) void {
    c.out_len += frame.encode(c.out[c.out_len..], status, data);
}

fn handle(c: *Conn, payload: []const u8) void {
    c.frames += 1;
    if (payload.len == 0) return reply(c, 1, "empty frame");
    const arg = payload[1..];
    switch (payload[0]) {
        'E' => reply(c, 0, arg),
        'U' => {
            var tmp: [frame.max_payload]u8 = undefined;
            for (arg, 0..) |b, i| tmp[i] = std.ascii.toUpper(b);
            reply(c, 0, tmp[0..arg.len]);
        },
        'S' => {
            var sum: u32 = 0;
            for (arg) |b| sum +%= b;
            var b4: [4]u8 = undefined;
            std.mem.writeInt(u32, &b4, sum, .big);
            reply(c, 0, &b4);
        },
        'C' => {
            var b4: [4]u8 = undefined;
            std.mem.writeInt(u32, &b4, c.frames, .big);
            reply(c, 0, &b4);
        },
        'Q' => {
            reply(c, 0, "bye");
            c.closing = true;
        },
        else => reply(c, 1, "unknown command"),
    }
}

/// Answer every complete frame we have room to answer.
fn pump(c: *Conn) void {
    while (!c.closing and c.out.len - c.out_len >= reply_room) {
        const maybe = c.dec.next() catch {
            reply(c, 1, "frame too large");
            c.closing = true;
            return;
        };
        const payload = maybe orelse return;
        handle(c, payload);
        c.dec.consume();
    }
}

fn flush(c: *Conn) void {
    while (c.out_off < c.out_len) {
        const n = net.send(c.fd, c.out[c.out_off..c.out_len]) catch return;
        c.out_off += n;
    }
    c.out_off = 0;
    c.out_len = 0;
}

fn update(c: *Conn, idx: usize) void {
    if (c.closing and c.out_len == 0) return drop(c);
    var ev: u32 = linux.EPOLL.RDHUP;
    if (!c.closing and c.dec.len < c.dec.buf.len) ev |= linux.EPOLL.IN;
    if (c.out_len > 0) ev |= linux.EPOLL.OUT;
    var e: linux.epoll_event = .{ .events = ev, .data = .{ .u64 = idx } };
    _ = linux.epoll_ctl(epfd, linux.EPOLL.CTL_MOD, c.fd, &e);
}

fn drop(c: *Conn) void {
    sys.print("closed after {d} frames\n", .{c.frames});
    sys.close(c.fd);
    c.* = .{};
    closed_count += 1;
}

pub fn main(init: std.process.Init) !void {
    var args = init.minimal.args.iterate();
    _ = args.next();
    const port = std.fmt.parseInt(u16, args.next() orelse "19503", 10) catch 19503;
    var max: u32 = 0;
    if (args.next()) |a| if (std.mem.eql(u8, a, "--max")) {
        max = std.fmt.parseInt(u32, args.next() orelse "1", 10) catch 1;
    };
    const lfd = try net.listen(port, 64);
    try net.setNonblock(lfd);
    epfd = @intCast(try sys.check(linux.epoll_create1(linux.EPOLL.CLOEXEC)));
    var le: linux.epoll_event = .{ .events = linux.EPOLL.IN, .data = .{ .u64 = max_conns } };
    _ = try sys.check(linux.epoll_ctl(epfd, linux.EPOLL.CTL_ADD, lfd, &le));
    sys.print("framed listening on 127.0.0.1:{d}\n", .{port});

    var events: [32]linux.epoll_event = undefined;
    while (max == 0 or closed_count < max) {
        const n = sys.check(linux.epoll_wait(epfd, &events, events.len, -1)) catch continue;
        for (events[0..n]) |ev| {
            const idx = ev.data.u64;
            if (idx == max_conns) { // a new connection
                const fd = sys.check(linux.accept4(lfd, null, null, linux.SOCK.NONBLOCK | linux.SOCK.CLOEXEC)) catch continue;
                const slot = for (&conns, 0..) |*c, i| {
                    if (c.fd < 0) break i;
                } else {
                    sys.close(@intCast(fd)); // full: refuse
                    continue;
                };
                conns[slot].fd = @intCast(fd);
                var ce: linux.epoll_event = .{ .events = linux.EPOLL.IN | linux.EPOLL.RDHUP, .data = .{ .u64 = slot } };
                _ = linux.epoll_ctl(epfd, linux.EPOLL.CTL_ADD, @intCast(fd), &ce);
                continue;
            }
            const c = &conns[idx];
            if (c.fd < 0) continue;
            if (ev.events & linux.EPOLL.ERR != 0) {
                drop(c);
                continue;
            }
            if (ev.events & linux.EPOLL.OUT != 0) {
                flush(c);
                pump(c);
                flush(c);
            }
            if (ev.events & (linux.EPOLL.IN | linux.EPOLL.RDHUP) != 0) {
                var tmp: [frame.max_payload + 2]u8 = undefined;
                const room = c.dec.buf.len - c.dec.len;
                if (room > 0) {
                    if (net.recv(c.fd, tmp[0..room])) |got| {
                        if (got == 0) {
                            drop(c);
                            continue;
                        }
                        _ = c.dec.feed(tmp[0..got]);
                        pump(c);
                        flush(c);
                    } else |e| switch (e) {
                        error.WouldBlock => {},
                        else => {
                            drop(c);
                            continue;
                        },
                    }
                }
            }
            update(c, idx);
        }
    }
}

test {
    _ = @import("frame.zig");
}
