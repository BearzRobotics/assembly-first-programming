//! Exercise 2: a UDP echo server and a client that sends each argument as its own datagram.
//!   udp_echo serve PORT          echo datagrams until killed
//!   udp_echo client PORT a b c   one datagram per argument; prints each echo
const std = @import("std");
const net = @import("net");
const sys = net.sys;
const linux = sys.linux;

pub fn main(init: std.process.Init) !void {
    var args = init.minimal.args.iterate();
    _ = args.next();
    const mode = args.next() orelse sys.exit(2);
    const port = std.fmt.parseInt(u16, args.next() orelse sys.exit(2), 10) catch sys.exit(2);
    const fd = try net.socket(linux.SOCK.DGRAM);
    if (std.mem.eql(u8, mode, "serve")) {
        try net.bind(fd, &net.addr(.{ 127, 0, 0, 1 }, port));
        sys.print("listening on 127.0.0.1:{d} (udp)\n", .{port});
        var buf: [2048]u8 = undefined;
        while (true) {
            var from: net.Addr = undefined;
            var flen: linux.socklen_t = @sizeOf(net.Addr);
            const n = sys.check(linux.recvfrom(fd, &buf, buf.len, 0, @ptrCast(&from), &flen)) catch continue;
            _ = linux.sendto(fd, &buf, n, 0, @ptrCast(&from), flen); // reply to whoever sent it
        }
    }
    try net.connect(fd, &net.addr(.{ 127, 0, 0, 1 }, port));
    while (args.next()) |msg| {
        _ = try net.send(fd, msg);
        if (!(try net.waitReadable(fd, 500))) {
            sys.print("no echo for '{s}'\n", .{msg});
            continue;
        }
        var buf: [2048]u8 = undefined;
        const n = try net.recv(fd, &buf);
        sys.print("echo: {s}\n", .{buf[0..n]});
    }
}
