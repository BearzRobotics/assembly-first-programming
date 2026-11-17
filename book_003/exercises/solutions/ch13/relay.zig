//! Challenge: `relay LISTEN_PORT TARGET_PORT`, a TCP forwarder on 127.0.0.1 built on epoll.
//! Each client connection gets an upstream connection; bytes are copied both ways with a buffer per direction,
//! partial writes are finished when the socket becomes writable, and an end-of-file on one side is passed on
//! as shutdown(SHUT_WR) once the data before it has been written. `--max N` stops after N pairs have closed.
const std = @import("std");
const net = @import("net");
const sys = net.sys;
const linux = sys.linux;

const Side = struct {
    fd: i32 = -1,
    buf: [16384]u8 = undefined, // bytes read from this side, waiting to be written to the other side
    len: usize = 0,
    off: usize = 0,
    eof: bool = false, // this side will send no more
    shut: bool = false, // we passed that on (shutdown of the other side's write half)
    fn pending(s: *const Side) bool {
        return s.off < s.len;
    }
};
const Pair = struct { side: [2]Side = .{ .{}, .{} }, live: bool = false };

var epfd: i32 = -1;
var pairs: [32]Pair = @splat(.{});
var closed: u32 = 0;

/// Move bytes from side `from` to side `to` as far as possible without blocking.
fn move(p: *Pair, from: usize) bool {
    const a = &p.side[from];
    const b = &p.side[1 - from];
    var progress = false;
    while (true) {
        if (a.pending()) {
            const n = net.send(b.fd, a.buf[a.off..a.len]) catch |e| switch (e) {
                error.WouldBlock => return progress,
                else => {
                    a.eof = true;
                    a.off = a.len; // the other side is gone: drop the data
                    return true;
                },
            };
            a.off += n;
            progress = true;
            continue;
        }
        if (!a.eof) {
            a.off = 0;
            a.len = 0;
            const n = net.recv(a.fd, &a.buf) catch |e| switch (e) {
                error.WouldBlock => return progress,
                else => {
                    a.eof = true;
                    return true;
                },
            };
            if (n == 0) a.eof = true else a.len = n;
            progress = true;
            continue;
        }
        if (!a.shut) {
            _ = linux.shutdown(b.fd, linux.SHUT.WR);
            a.shut = true;
            progress = true;
        }
        return progress;
    }
}

fn interest(p: *Pair, idx: usize) void {
    for (0..2) |i| {
        const me = &p.side[i];
        const other = &p.side[1 - i];
        var ev: u32 = 0;
        if (!me.eof and !me.pending()) ev |= linux.EPOLL.IN;
        if (other.pending()) ev |= linux.EPOLL.OUT; // data waiting to be written into me
        var e: linux.epoll_event = .{ .events = ev, .data = .{ .u64 = idx * 2 + i } };
        _ = linux.epoll_ctl(epfd, linux.EPOLL.CTL_MOD, me.fd, &e);
    }
}

pub fn main(init: std.process.Init) !void {
    var args = init.minimal.args.iterate();
    _ = args.next();
    const lport = try std.fmt.parseInt(u16, args.next() orelse sys.exit(2), 10);
    const tport = try std.fmt.parseInt(u16, args.next() orelse sys.exit(2), 10);
    var max: u32 = 0;
    if (args.next()) |a| if (std.mem.eql(u8, a, "--max")) {
        max = try std.fmt.parseInt(u32, args.next() orelse "1", 10);
    };
    const lfd = try net.listen(lport, 32);
    try net.setNonblock(lfd);
    epfd = @intCast(try sys.check(linux.epoll_create1(linux.EPOLL.CLOEXEC)));
    var le: linux.epoll_event = .{ .events = linux.EPOLL.IN, .data = .{ .u64 = 1000 } };
    _ = try sys.check(linux.epoll_ctl(epfd, linux.EPOLL.CTL_ADD, lfd, &le));
    sys.print("relay listening on 127.0.0.1:{d} -> {d}\n", .{ lport, tport });
    var events: [32]linux.epoll_event = undefined;
    while (max == 0 or closed < max) {
        const n = sys.check(linux.epoll_wait(epfd, &events, events.len, -1)) catch continue;
        for (events[0..n]) |ev| {
            if (ev.data.u64 == 1000) {
                const cfd: i32 = @intCast(sys.check(linux.accept4(lfd, null, null, linux.SOCK.CLOEXEC)) catch continue);
                const ufd = net.dial(.{ 127, 0, 0, 1 }, tport) catch {
                    sys.close(cfd);
                    continue;
                };
                const slot = for (&pairs, 0..) |*p, i| {
                    if (!p.live) break i;
                } else {
                    sys.close(cfd);
                    sys.close(ufd);
                    continue;
                };
                pairs[slot] = .{ .live = true };
                pairs[slot].side[0].fd = cfd;
                pairs[slot].side[1].fd = ufd;
                try net.setNonblock(cfd);
                try net.setNonblock(ufd);
                for (0..2) |i| {
                    var e: linux.epoll_event = .{ .events = linux.EPOLL.IN, .data = .{ .u64 = slot * 2 + i } };
                    _ = linux.epoll_ctl(epfd, linux.EPOLL.CTL_ADD, pairs[slot].side[i].fd, &e);
                }
                continue;
            }
            const idx = ev.data.u64 / 2;
            const p = &pairs[idx];
            if (!p.live) continue;
            while (move(p, 0) or move(p, 1)) {}
            const done = p.side[0].eof and p.side[1].eof and p.side[0].shut and p.side[1].shut;
            if (done) {
                sys.close(p.side[0].fd);
                sys.close(p.side[1].fd);
                p.* = .{};
                closed += 1;
                continue;
            }
            interest(p, idx);
        }
    }
}
