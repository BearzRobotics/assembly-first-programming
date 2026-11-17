//! Provoke the network errors a program must handle, and print what the kernel reports.
const std = @import("std");
const sys = @import("sys.zig");
const net = @import("net.zig");
const linux = sys.linux;

fn report(what: []const u8, r: anytype) void {
    if (r) |_| {
        sys.print("{s}: ok\n", .{what});
    } else |e| {
        sys.print("{s}: {s} ({s})\n", .{ what, @errorName(e), sys.errName() });
    }
}

pub fn main() !void {
    const lo = [4]u8{ 127, 0, 0, 1 };

    // 1. nobody listens on the port: connect is refused
    const l0 = try net.listen(0, 1);
    const closed_port = try net.localPort(l0);
    sys.close(l0);
    if (net.dial(lo, closed_port)) |fd| {
        sys.close(fd);
        sys.print("connect to a closed port: ok\n", .{});
    } else |e| sys.print("connect to a closed port: {s} ({s})\n", .{ @errorName(e), sys.errName() });

    // 2. the port is taken
    const l1 = try net.listen(0, 1);
    const taken = try net.localPort(l1);
    const l2 = try net.socket(linux.SOCK.STREAM);
    try net.setReuse(l2);
    report("bind to a port in use", net.bind(l2, &net.addr(lo, taken)));
    sys.close(l2);

    // 3. a non-blocking read with nothing to read
    const c = try net.dial(lo, taken);
    const s: i32 = @intCast(try sys.check(linux.accept4(l1, null, null, linux.SOCK.CLOEXEC)));
    try net.setNonblock(c);
    var buf: [16]u8 = undefined;
    report("recv on an idle non-blocking socket", net.recv(c, &buf));

    // 4. a timeout is not an error code from the kernel: poll just says nothing arrived
    sys.print("wait 50 ms for data: {s}\n", .{if (try net.waitReadable(c, 50)) "data" else "timeout"});

    // 5. the peer resets the connection (SO_LINGER with a zero timeout sends RST on close)
    const lg: linux.linger = .{ .onoff = 1, .linger = 0 };
    _ = try sys.check(linux.setsockopt(s, linux.SOL.SOCKET, linux.SO.LINGER, std.mem.asBytes(&lg), @sizeOf(linux.linger)));
    sys.close(s);
    sys.sleepMs(50);
    report("recv after the peer reset", net.recv(c, &buf));
    sys.close(c);

    // 6. writing to a closed peer: the first send is accepted, the later ones fail (MSG_NOSIGNAL: no SIGPIPE)
    const c2 = try net.dial(lo, taken);
    const s2: i32 = @intCast(try sys.check(linux.accept4(l1, null, null, linux.SOCK.CLOEXEC)));
    sys.close(s2);
    sys.sleepMs(50);
    report("first send after the peer closed", net.send(c2, "x"));
    sys.sleepMs(50);
    report("second send after the peer closed", net.send(c2, "x"));
    sys.close(c2);
    sys.close(l1);

    // 7. raw sockets need CAP_NET_RAW; ICMP datagram ("ping") sockets do not when ping_group_range allows
    if (linux.getuid() == 0) {
        sys.print("raw socket: skipped (running as root)\n", .{});
    } else {
        const rc = linux.socket(linux.AF.INET, linux.SOCK.RAW, linux.IPPROTO.ICMP);
        if (sys.check(rc)) |fd| {
            sys.close(@intCast(fd));
            sys.print("raw socket: ok\n", .{});
        } else |e| sys.print("raw socket: {s} ({s})\n", .{ @errorName(e), sys.errName() });
    }
}
