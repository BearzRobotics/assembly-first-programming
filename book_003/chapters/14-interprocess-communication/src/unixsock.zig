//! UNIX domain sockets: sockets whose address is a file name (or an abstract name), for processes on one machine.
//! `unixsock DIR` runs five experiments; the socket file is made in DIR.
const std = @import("std");
const sys = @import("sys.zig");
const linux = sys.linux;

const Ucred = extern struct { pid: i32, uid: u32, gid: u32 };

fn unixAddr(path: []const u8, abstract: bool) linux.sockaddr.un {
    var a: linux.sockaddr.un = .{ .path = @splat(0) };
    if (abstract) { // an abstract name starts with a NUL byte and is not a file: it vanishes with the last socket
        @memcpy(a.path[1..][0..path.len], path);
    } else {
        @memcpy(a.path[0..path.len], path);
    }
    return a;
}

fn addrLen(path: []const u8, abstract: bool) u32 {
    return @intCast(@sizeOf(linux.sa_family_t) + path.len + @as(usize, if (abstract) 1 else 1)); // path plus its NUL (or the leading NUL)
}

fn serverSocket(path: []const u8, abstract: bool) !i32 {
    const fd: i32 = @intCast(try sys.check(linux.socket(linux.AF.UNIX, linux.SOCK.STREAM | linux.SOCK.CLOEXEC, 0)));
    const a = unixAddr(path, abstract);
    _ = try sys.check(linux.bind(fd, @ptrCast(&a), addrLen(path, abstract)));
    _ = try sys.check(linux.listen(fd, 4));
    return fd;
}

fn clientSocket(path: []const u8, abstract: bool) !i32 {
    const fd: i32 = @intCast(try sys.check(linux.socket(linux.AF.UNIX, linux.SOCK.STREAM | linux.SOCK.CLOEXEC, 0)));
    const a = unixAddr(path, abstract);
    _ = try sys.check(linux.connect(fd, &a, addrLen(path, abstract)));
    return fd;
}

pub fn main(init: std.process.Init) !void {
    var it = init.minimal.args.iterate();
    _ = it.next();
    const dir = it.next() orelse sys.exit(2);
    var pathbuf: [128]u8 = undefined;
    const path = try std.fmt.bufPrint(&pathbuf, "{s}/echo.sock", .{dir});
    var pathz: [129]u8 = undefined;
    @memcpy(pathz[0..path.len], path);
    pathz[path.len] = 0;

    // 1. a socketpair: two connected sockets, no name at all
    var sp: [2]i32 = undefined;
    _ = try sys.check(linux.socketpair(linux.AF.UNIX, linux.SOCK.STREAM, 0, &sp));
    _ = try sys.write(sp[0], "ping");
    var buf: [16]u8 = undefined;
    var n = try sys.read(sp[1], &buf);
    sys.print("socketpair: the other end read {s}\n", .{buf[0..n]});
    _ = try sys.write(sp[1], "pong");
    n = try sys.read(sp[0], &buf);
    sys.print("socketpair: and it is two-way: {s} came back\n", .{buf[0..n]});
    sys.close(sp[0]);
    sys.close(sp[1]);

    // 2. a datagram socketpair keeps message boundaries, like UDP
    _ = try sys.check(linux.socketpair(linux.AF.UNIX, linux.SOCK.DGRAM, 0, &sp));
    _ = try sys.write(sp[0], "ab");
    _ = try sys.write(sp[0], "cd");
    n = try sys.read(sp[1], &buf);
    sys.print("datagram pair: two writes, first read returned {d} bytes\n", .{n});
    sys.close(sp[0]);
    sys.close(sp[1]);

    // 3. a named socket: the server binds a file name, the client connects to it; the server asks who is calling
    const lfd = try serverSocket(path, false);
    const pid = try sys.fork();
    if (pid == 0) {
        const c = clientSocket(path, false) catch sys.exit(1);
        _ = sys.write(c, "hello from the client") catch sys.exit(1);
        sys.sleepMs(200); // stay connected until the server has looked at us
        sys.exit(0);
    }
    const conn: i32 = @intCast(try sys.check(linux.accept4(lfd, null, null, linux.SOCK.CLOEXEC)));
    var big: [64]u8 = undefined;
    n = try sys.read(conn, &big);
    var cred: Ucred = undefined;
    var clen: linux.socklen_t = @sizeOf(Ucred);
    _ = try sys.check(linux.getsockopt(conn, linux.SOL.SOCKET, linux.SO.PEERCRED, std.mem.asBytes(&cred), &clen));
    sys.print("named socket: read '{s}'\n", .{big[0..n]});
    sys.print("SO_PEERCRED: the peer's pid is the child's: {}, uid is ours: {}\n", .{ cred.pid == pid, cred.uid == linux.getuid() });
    _ = try sys.waitFor(pid);
    sys.close(conn);
    sys.close(lfd);

    // 4. the file stays after the server is gone, and binding to it again fails until it is removed
    const stale = if (sys.check(linux.access(@ptrCast(&pathz), linux.F_OK))) |_| true else |_| false;
    sys.print("after close, the socket file still exists: {}\n", .{stale});
    if (serverSocket(path, false)) |fd| {
        sys.close(fd);
        sys.print("second bind: ok?!\n", .{});
    } else |e| sys.print("second bind: {s} ({s})\n", .{ @errorName(e), sys.errName() });
    _ = linux.unlink(@ptrCast(&pathz));

    // 5. an abstract name needs no file and no cleanup
    const afd = try serverSocket("zig-book3-ch14", true);
    sys.close(afd);
    const afd2 = try serverSocket("zig-book3-ch14", true);
    sys.close(afd2);
    sys.print("abstract name: bound twice in a row, no file to remove\n", .{});
}
