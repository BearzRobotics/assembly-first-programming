//! The simplest server: one blocking client at a time. `echo1 PORT [--once]`.
const std = @import("std");
const sys = @import("sys.zig");
const net = @import("net.zig");
const linux = sys.linux;

pub fn main(init: std.process.Init) !void {
    var args = init.minimal.args.iterate();
    _ = args.next();
    const port = std.fmt.parseInt(u16, args.next() orelse "19501", 10) catch 19501;
    const once = if (args.next()) |a| std.mem.eql(u8, a, "--once") else false;
    const lfd = try net.listen(port, 16);
    sys.print("echo1 listening on 127.0.0.1:{d}\n", .{port});
    while (true) {
        const cfd: i32 = @intCast(try sys.check(linux.accept4(lfd, null, null, linux.SOCK.CLOEXEC)));
        var total: usize = 0;
        var buf: [4096]u8 = undefined;
        while (true) {
            const n = net.recv(cfd, &buf) catch break;
            if (n == 0) break; // the peer closed its side
            net.sendAll(cfd, buf[0..n]) catch break;
            total += n;
        }
        sys.close(cfd);
        sys.print("served a client, echoed {d} bytes\n", .{total});
        if (once) return;
    }
}
