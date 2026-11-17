//! capshow: the process's privileges as the kernel reports them in /proc/self/status, with the capability masks decoded.
//!   capshow            this process        capshow --decode HEX      decode a mask
const std = @import("std");

const names = [_][]const u8{
    "chown", "dac_override", "dac_read_search", "fowner", "fsetid", "kill", "setgid", "setuid", "setpcap", "linux_immutable",
    "net_bind_service", "net_broadcast", "net_admin", "net_raw", "ipc_lock", "ipc_owner", "sys_module", "sys_rawio", "sys_chroot",
    "sys_ptrace", "sys_pacct", "sys_admin", "sys_boot", "sys_nice", "sys_resource", "sys_time", "sys_tty_config", "mknod", "lease",
    "audit_write", "audit_control", "setfcap", "mac_override", "mac_admin", "syslog", "wake_alarm", "block_suspend", "audit_read",
    "perfmon", "bpf", "checkpoint_restore",
};

pub fn decode(mask: u64, out: *std.Io.Writer) !void {
    if (mask == 0) return out.writeAll("(none)");
    var count: usize = 0;
    for (names, 0..) |n, bit| {
        if (mask >> @intCast(bit) & 1 == 1) {
            if (count > 0) try out.writeAll(",");
            try out.writeAll(n);
            count += 1;
        }
    }
    if (count == 0) try out.print("(bits above {d})", .{names.len - 1});
}

pub fn main(init: std.process.Init) !void {
    const gpa = init.arena.allocator();
    const io = init.io;
    var buf: [4096]u8 = undefined;
    var w = std.Io.File.stdout().writer(io, &buf);
    const out = &w.interface;
    var args = init.minimal.args.iterate();
    _ = args.next();
    if (args.next()) |a| {
        if (std.mem.eql(u8, a, "--decode")) {
            const hex = args.next() orelse "0";
            const mask = try std.fmt.parseInt(u64, hex, 16);
            try out.print("{x:0>16} ", .{mask});
            try decode(mask, out);
            try out.writeAll("\n");
            try out.flush();
            return;
        }
    }
    // /proc files report a size of 0, so read until the kernel says there is no more
    const status = try gpa.alloc(u8, 1 << 14);
    const fd_rc = std.os.linux.open("/proc/self/status", .{ .ACCMODE = .RDONLY }, 0);
    if (std.os.linux.errno(fd_rc) != .SUCCESS) return error.CannotOpenStatus;
    const fd: i32 = @intCast(fd_rc);
    var got: usize = 0;
    while (got < status.len) {
        const n = std.os.linux.read(fd, status[got..].ptr, status.len - got);
        if (std.os.linux.errno(n) != .SUCCESS or n == 0) break;
        got += n;
    }
    _ = std.os.linux.close(fd);
    const text = status[0..got];
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |line| {
        for ([_][]const u8{ "CapInh", "CapPrm", "CapEff", "CapBnd", "CapAmb" }) |key| {
            if (std.mem.startsWith(u8, line, key) and line[key.len] == ':') {
                const hex = std.mem.trim(u8, line[key.len + 1 ..], " \t");
                const mask = try std.fmt.parseInt(u64, hex, 16);
                try out.print("{s}: {s} ", .{ key, hex });
                try decode(mask, out);
                try out.writeAll("\n");
            }
        }
        for ([_][]const u8{ "NoNewPrivs", "Seccomp" }) |key| {
            if (std.mem.startsWith(u8, line, key) and line[key.len] == ':') {
                try out.print("{s}: {s}\n", .{ key, std.mem.trim(u8, line[key.len + 1 ..], " \t") });
            }
        }
    }
    try out.flush();
}
