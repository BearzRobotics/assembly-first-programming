//! userns: what an unprivileged process can do with a user namespace: become "root" inside a private world that owns
//! its own network devices and host name, without gaining anything outside.
const std = @import("std");
const linux = std.os.linux;

fn say(msg: []const u8) void {
    _ = linux.write(1, msg.ptr, msg.len);
}

fn sayf(comptime fmt: []const u8, args: anytype) void {
    var b: [256]u8 = undefined;
    say(std.fmt.bufPrint(&b, fmt, args) catch return);
}

fn writeFile(path: [*:0]const u8, text: []const u8) bool {
    const rc = linux.open(path, .{ .ACCMODE = .WRONLY }, 0);
    if (linux.errno(rc) != .SUCCESS) return false;
    const fd: i32 = @intCast(rc);
    const n = linux.write(fd, text.ptr, text.len);
    _ = linux.close(fd);
    return linux.errno(n) == .SUCCESS;
}

fn hostname(buf: *[65]u8) []const u8 {
    var u: linux.utsname = undefined;
    _ = linux.uname(&u);
    const n = std.mem.indexOfScalar(u8, &u.nodename, 0) orelse u.nodename.len;
    @memcpy(buf[0..n], u.nodename[0..n]);
    return buf[0..n];
}

fn netDevices(buf: []u8) []const u8 {
    const rc = linux.open("/proc/net/dev", .{ .ACCMODE = .RDONLY }, 0);
    if (linux.errno(rc) != .SUCCESS) return "";
    const fd: i32 = @intCast(rc);
    const n = linux.read(fd, buf.ptr, buf.len);
    _ = linux.close(fd);
    var names: usize = 0;
    var out_len: usize = 0;
    var it = std.mem.splitScalar(u8, buf[0..n], '\n');
    var line_no: usize = 0;
    while (it.next()) |line| : (line_no += 1) {
        if (line_no < 2 or line.len == 0) continue;
        const colon = std.mem.indexOfScalar(u8, line, ':') orelse continue;
        const name = std.mem.trim(u8, line[0..colon], " ");
        if (names > 0) {
            buf[out_len] = ' ';
            out_len += 1;
        }
        std.mem.copyForwards(u8, buf[out_len .. out_len + name.len], name);
        out_len += name.len;
        names += 1;
    }
    return buf[0..out_len];
}

pub fn main(init: std.process.Init) !void {
    _ = init;
    const uid = linux.getuid();
    const gid = linux.getgid();
    var hb: [65]u8 = undefined;
    sayf("before: uid {d}, host name {s}\n", .{ uid, hostname(&hb) });
    const pid = linux.fork();
    if (pid == 0) {
        const rc = linux.unshare(linux.CLONE.NEWUSER | linux.CLONE.NEWNET | linux.CLONE.NEWUTS);
        if (linux.errno(rc) != .SUCCESS) {
            sayf("user namespaces are not available here: unshare says {s}\n", .{@tagName(linux.errno(rc))});
            linux.exit_group(77);
        }
        var m: [64]u8 = undefined;
        // map our outer uid/gid to 0 inside; "deny" setgroups first, as the kernel requires of an unprivileged process
        _ = writeFile("/proc/self/setgroups", "deny");
        _ = writeFile("/proc/self/uid_map", std.fmt.bufPrint(&m, "0 {d} 1\n", .{uid}) catch "");
        _ = writeFile("/proc/self/gid_map", std.fmt.bufPrint(&m, "0 {d} 1\n", .{gid}) catch "");
        var hb2: [65]u8 = undefined;
        const h = "sandbox";
        const sh = linux.syscall2(.sethostname, @intFromPtr(h.ptr), h.len);
        var nb: [2048]u8 = undefined;
        sayf("inside: uid {d}, sethostname {s}, host name {s}, network devices: {s}\n", .{ linux.getuid(), if (linux.errno(sh) == .SUCCESS) "worked" else "failed", hostname(&hb2), netDevices(&nb) });
        // what "root" in here is worth outside: nothing
        const rc2 = linux.open("/etc/shadow", .{ .ACCMODE = .RDONLY }, 0);
        sayf("inside: open(/etc/shadow) {s}\n", .{if (linux.errno(rc2) == .SUCCESS) "worked" else @tagName(linux.errno(rc2))});
        linux.exit_group(0);
    }
    var status: i32 = 0;
    _ = linux.wait4(@intCast(pid), &status, 0, null);
    sayf("after: uid {d}, host name {s}\n", .{ linux.getuid(), hostname(&hb) });
    if (linux.W.IFEXITED(@bitCast(status)) and linux.W.EXITSTATUS(@bitCast(status)) == 77) std.process.exit(77);
}
