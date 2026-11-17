//! Print the bytes of the sockaddr_in the kernel receives for "IP:PORT".
const std = @import("std");
const sys = @import("sys.zig");
const net = @import("net.zig");

pub fn main(init: std.process.Init) !void {
    var args = init.minimal.args.iterate();
    _ = args.next();
    const spec = args.next() orelse {
        sys.eprint("usage: addr IP:PORT\n", .{});
        sys.exit(2);
    };
    const colon = std.mem.lastIndexOfScalar(u8, spec, ':') orelse sys.exit(2);
    const ip = net.parseIp4(spec[0..colon]) catch {
        sys.eprint("addr: bad address\n", .{});
        sys.exit(1);
    };
    const port = std.fmt.parseInt(u16, spec[colon + 1 ..], 10) catch {
        sys.eprint("addr: bad port\n", .{});
        sys.exit(1);
    };
    const a = net.addr(ip, port);
    sys.print("sizeof {d}\n", .{@sizeOf(net.Addr)});
    for (std.mem.asBytes(&a)) |byte| sys.print("{x:0>2} ", .{byte});
    sys.print("\n", .{});
}
