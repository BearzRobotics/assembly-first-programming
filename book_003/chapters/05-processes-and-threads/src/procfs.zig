//! Reading what the kernel tells us about a process: /proc/PID/stat, /proc/PID/status, /proc/PID/fd.
const std = @import("std");
const sys = @import("sys.zig");

pub const Stat = struct {
    pid: i32,
    comm: [16]u8 = undefined, // the process name, at most 15 bytes (TASK_COMM_LEN is 16)
    comm_len: usize = 0,
    state: u8, // R running, S sleeping, D disk wait, Z zombie, T stopped, ...
    ppid: i32,
    pgrp: i32,
    session: i32,
    num_threads: i64,
    start_time_ticks: u64, // since boot, in clock ticks
    vsize: u64, // virtual size, bytes
    rss_pages: i64,
    minflt: u64,
    majflt: u64,

    pub fn name(s: *const Stat) []const u8 {
        return s.comm[0..s.comm_len];
    }
};

/// Parse the one line of /proc/PID/stat. The name is in parentheses and may itself contain spaces and parentheses,
/// so the parser looks for the LAST ")" (proc(5) says to).
pub fn parseStat(line: []const u8) !Stat {
    const open = std.mem.indexOfScalar(u8, line, '(') orelse return error.BadStat;
    const close = std.mem.lastIndexOfScalar(u8, line, ')') orelse return error.BadStat;
    var s: Stat = undefined;
    s.pid = try std.fmt.parseInt(i32, std.mem.trim(u8, line[0..open], " "), 10);
    const nm = line[open + 1 .. close];
    s.comm_len = @min(nm.len, s.comm.len);
    @memcpy(s.comm[0..s.comm_len], nm[0..s.comm_len]);
    // fields after the name, numbered as in proc(5): field 3 is the state
    var f = std.mem.tokenizeScalar(u8, std.mem.trim(u8, line[close + 1 ..], " \n"), ' ');
    var i: usize = 3;
    s.state = 0;
    s.ppid = 0;
    s.pgrp = 0;
    s.session = 0;
    s.num_threads = 0;
    s.start_time_ticks = 0;
    s.vsize = 0;
    s.rss_pages = 0;
    s.minflt = 0;
    s.majflt = 0;
    while (f.next()) |tok| : (i += 1) {
        switch (i) {
            3 => s.state = tok[0],
            4 => s.ppid = try std.fmt.parseInt(i32, tok, 10),
            5 => s.pgrp = try std.fmt.parseInt(i32, tok, 10),
            6 => s.session = try std.fmt.parseInt(i32, tok, 10),
            10 => s.minflt = try std.fmt.parseInt(u64, tok, 10),
            12 => s.majflt = try std.fmt.parseInt(u64, tok, 10),
            20 => s.num_threads = try std.fmt.parseInt(i64, tok, 10),
            22 => s.start_time_ticks = try std.fmt.parseInt(u64, tok, 10),
            23 => s.vsize = try std.fmt.parseInt(u64, tok, 10),
            24 => s.rss_pages = try std.fmt.parseInt(i64, tok, 10),
            else => {},
        }
    }
    return s;
}

pub fn readStat(pid_text: []const u8) !Stat {
    var path: [64:0]u8 = undefined;
    const p = try std.fmt.bufPrintSentinel(&path, "/proc/{s}/stat", .{pid_text}, 0);
    var buf: [2048]u8 = undefined;
    return parseStat(try sys.readFile(p, &buf));
}

/// Value of a "Key:\tvalue" line of /proc/PID/status (for example "VmRSS" or "voluntary_ctxt_switches").
pub fn statusField(status: []const u8, key: []const u8) ?[]const u8 {
    var lines = std.mem.splitScalar(u8, status, '\n');
    while (lines.next()) |l| {
        if (l.len > key.len and std.mem.startsWith(u8, l, key) and l[key.len] == ':')
            return std.mem.trim(u8, l[key.len + 1 ..], " \t");
    }
    return null;
}

/// How many descriptors the process has open: the entries of /proc/PID/fd (needs the same user, or privilege).
pub fn countFds(pid_text: []const u8) !usize {
    const linux = std.os.linux;
    var path: [64:0]u8 = undefined;
    const p = try std.fmt.bufPrintSentinel(&path, "/proc/{s}/fd", .{pid_text}, 0);
    const fd: i32 = @intCast(try sys.check(linux.openat(linux.AT.FDCWD, p.ptr, .{ .ACCMODE = .RDONLY, .DIRECTORY = true, .CLOEXEC = true }, 0)));
    defer _ = linux.close(fd);
    var buf: [4096]u8 align(8) = undefined;
    var n: usize = 0;
    while (true) {
        const got = try sys.check(linux.getdents64(fd, &buf, buf.len));
        if (got == 0) break;
        var off: usize = 0;
        while (off < got) {
            const ent: *align(1) linux.dirent64 = @ptrCast(&buf[off]);
            const nm = std.mem.sliceTo(@as([*:0]const u8, @ptrCast(&ent.name)), 0);
            if (!std.mem.eql(u8, nm, ".") and !std.mem.eql(u8, nm, "..")) n += 1;
            off += ent.reclen;
        }
    }
    return n;
}

test "parseStat survives a name with spaces and parentheses" {
    const line = "4242 (a b) c) S 1 4242 4242 0 -1 4194560 100 0 7 0 0 0 0 0 20 0 3 0 12345 1000000 250 18446744073709551615 0 0 0 0 0 0 0 0 0 0 0 0 17 0 0 0 0 0 0";
    const s = try parseStat(line);
    try std.testing.expectEqualStrings("a b) c", s.name());
    try std.testing.expectEqual(@as(u8, 'S'), s.state);
    try std.testing.expectEqual(@as(i32, 1), s.ppid);
    try std.testing.expectEqual(@as(i64, 3), s.num_threads);
    try std.testing.expectEqual(@as(u64, 12345), s.start_time_ticks);
    try std.testing.expectEqual(@as(u64, 1000000), s.vsize);
    try std.testing.expectEqual(@as(i64, 250), s.rss_pages);
    try std.testing.expectEqual(@as(u64, 100), s.minflt);
    try std.testing.expectEqual(@as(u64, 7), s.majflt);
}

test "our own stat, status and fds" {
    const s = try readStat("self");
    try std.testing.expect(s.pid > 1 and s.ppid >= 1);
    try std.testing.expect(s.num_threads >= 1);
    var buf: [4096]u8 = undefined;
    const st = try sys.readFile("/proc/self/status", &buf);
    try std.testing.expect(statusField(st, "Name") != null);
    try std.testing.expect(try countFds("self") >= 3);
}
