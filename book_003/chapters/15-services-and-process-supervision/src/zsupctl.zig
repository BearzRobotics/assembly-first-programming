//! zsupctl: talk to a running zsup over its control socket.
//!   zsupctl --socket PATH status [-v] | start NAME | stop NAME | restart NAME | reload | shutdown
//!   zsupctl --socket PATH wait NAME STATE [TIMEOUT_MS]    poll `status` until NAME is in STATE (exit 1 on timeout)
//! The exit status is 0 if the reply does not start with "error:".
const std = @import("std");
const sys = @import("sys.zig");
const linux = sys.linux;

fn roundTrip(path: []const u8, line: []const u8, out: []u8) !usize {
    var a: linux.sockaddr.un = .{ .path = @splat(0) };
    if (path.len >= a.path.len) return error.Invalid;
    @memcpy(a.path[0..path.len], path);
    const len: u32 = @intCast(@sizeOf(linux.sa_family_t) + path.len + 1);
    const fd: i32 = @intCast(try sys.check(linux.socket(linux.AF.UNIX, linux.SOCK.STREAM | linux.SOCK.CLOEXEC, 0)));
    defer sys.close(fd);
    _ = try sys.check(linux.connect(fd, &a, len));
    var msg: [300]u8 = undefined;
    const text = try std.fmt.bufPrint(&msg, "{s}\n", .{line});
    _ = try sys.check(linux.sendto(fd, text.ptr, text.len, linux.MSG.NOSIGNAL, null, 0));
    var n: usize = 0;
    while (n < out.len) {
        const got = try sys.read(fd, out[n..]);
        if (got == 0) break;
        n += got;
    }
    return n;
}

pub fn main(init: std.process.Init) !void {
    var sock: ?[]const u8 = null;
    var words: [8][]const u8 = undefined;
    var n: usize = 0;
    var it = init.minimal.args.iterate();
    _ = it.next();
    while (it.next()) |a| {
        if (std.mem.eql(u8, a, "--socket")) {
            sock = it.next() orelse sys.exit(2);
        } else if (n < words.len) {
            words[n] = a;
            n += 1;
        }
    }
    if (sock == null or n == 0) {
        sys.eprint("usage: zsupctl --socket PATH status|start NAME|stop NAME|restart NAME|reload|shutdown|wait NAME STATE [MS]\n", .{});
        sys.exit(2);
    }
    var reply: [2048]u8 = undefined;
    if (std.mem.eql(u8, words[0], "wait")) {
        if (n < 3) sys.exit(2);
        const timeout: u64 = if (n >= 4) std.fmt.parseInt(u64, words[3], 10) catch 5000 else 5000;
        const t0 = sys.nowMs();
        var last: usize = 0;
        while (true) {
            last = roundTrip(sock.?, "status", &reply) catch 0;
            var lines = std.mem.splitScalar(u8, reply[0..last], '\n');
            while (lines.next()) |l| {
                var f = std.mem.tokenizeScalar(u8, l, ' ');
                const name = f.next() orelse continue;
                const state = f.next() orelse continue;
                if (std.mem.eql(u8, name, words[1]) and std.mem.eql(u8, state, words[2])) {
                    sys.print("{s} is {s}\n", .{ words[1], words[2] });
                    return;
                }
            }
            if (sys.nowMs() - t0 > timeout) {
                sys.eprint("zsupctl: {s} is not {s} after {d} ms\n", .{ words[1], words[2], timeout });
                sys.exit(1);
            }
            sys.sleepMs(20);
        }
    }
    var line: [300]u8 = undefined;
    var len: usize = 0;
    for (words[0..n], 0..) |w, i| {
        if (i > 0) {
            line[len] = ' ';
            len += 1;
        }
        @memcpy(line[len..][0..w.len], w);
        len += w.len;
    }
    const got = roundTrip(sock.?, line[0..len], &reply) catch |e| {
        sys.eprint("zsupctl: cannot talk to {s}: {s} ({s})\n", .{ sock.?, @errorName(e), sys.errName() });
        sys.exit(1);
    };
    sys.writeAll(1, reply[0..got]);
    if (std.mem.startsWith(u8, reply[0..got], "error:")) sys.exit(1);
}
