//! pinspect PID|self               facts about one process, from /proc
//! pinspect --tree PID|self [--no-pids]   the process and its descendants (what fork made)
const std = @import("std");
const linux = std.os.linux;
const lib = @import("lib");
const procfs = lib.procfs;
const sys = lib.sys;

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const gpa = init.gpa;
    var obuf: [4096]u8 = undefined;
    var ow = std.Io.File.stdout().writer(io, &obuf);
    const out = &ow.interface;
    defer out.flush() catch {};

    var it = init.minimal.args.iterate();
    _ = it.next();
    var tree = false;
    var pids = true;
    var target: ?[:0]const u8 = null;
    while (it.next()) |a| {
        if (std.mem.eql(u8, a, "--tree")) tree = true else if (std.mem.eql(u8, a, "--no-pids")) pids = false else target = a;
    }
    const t = target orelse {
        try out.print("usage: pinspect [--tree [--no-pids]] PID|self\n", .{});
        return;
    };
    if (tree) return printTree(gpa, out, t, pids);
    try printOne(out, t);
}

fn printOne(out: *std.Io.Writer, t: []const u8) !void {
    const s = procfs.readStat(t) catch {
        try out.print("pinspect: cannot read process {s}\n", .{t});
        return;
    };
    var path: [64:0]u8 = undefined;
    var sbuf: [4096]u8 = undefined;
    const status = try sys.readFile(try std.fmt.bufPrintSentinel(&path, "/proc/{s}/status", .{t}, 0), &sbuf);
    try out.print("name:       {s}\n", .{s.name()});
    try out.print("state:      {c}\n", .{s.state});
    try out.print("threads:    {d}\n", .{s.num_threads});
    try out.print("open fds:   {d}\n", .{try procfs.countFds(t)});
    try out.print("vm size:    {d} kB\n", .{s.vsize / 1024});
    try out.print("resident:   {d} kB\n", .{@as(u64, @intCast(s.rss_pages)) * 4});
    try out.print("uid:        {s}\n", .{procfs.statusField(status, "Uid") orelse "?"});
    try out.print("voluntary context switches:   {s}\n", .{procfs.statusField(status, "voluntary_ctxt_switches") orelse "?"});
    try out.print("involuntary context switches: {s}\n", .{procfs.statusField(status, "nonvoluntary_ctxt_switches") orelse "?"});
}

const Entry = struct { pid: i32, ppid: i32, state: u8, name: [16]u8, name_len: usize };

fn printTree(gpa: std.mem.Allocator, out: *std.Io.Writer, root_text: []const u8, pids: bool) !void {
    // every process the kernel shows us: the numeric entries of /proc
    var entries: std.ArrayList(Entry) = .empty;
    defer entries.deinit(gpa);
    const fd: i32 = @intCast(try sys.check(linux.openat(linux.AT.FDCWD, "/proc", .{ .ACCMODE = .RDONLY, .DIRECTORY = true, .CLOEXEC = true }, 0)));
    defer _ = linux.close(fd);
    var buf: [8192]u8 align(8) = undefined;
    while (true) {
        const got = try sys.check(linux.getdents64(fd, &buf, buf.len));
        if (got == 0) break;
        var off: usize = 0;
        while (off < got) {
            const ent: *align(1) linux.dirent64 = @ptrCast(&buf[off]);
            off += ent.reclen;
            const nm = std.mem.sliceTo(@as([*:0]const u8, @ptrCast(&ent.name)), 0);
            _ = std.fmt.parseInt(i32, nm, 10) catch continue;
            const s = procfs.readStat(nm) catch continue; // it may have exited since the listing
            try entries.append(gpa, .{ .pid = s.pid, .ppid = s.ppid, .state = s.state, .name = s.comm, .name_len = s.comm_len });
        }
    }
    const root_stat = try procfs.readStat(root_text);
    const me: i32 = @intCast(linux.getpid());
    try show(out, entries.items, root_stat.pid, 0, me, pids);
}

fn show(out: *std.Io.Writer, all: []const Entry, pid: i32, depth: usize, skip: i32, pids: bool) !void {
    for (all) |e| if (e.pid == pid) {
        try out.splatByteAll(' ', depth * 2);
        if (pids) try out.print("{d} ", .{e.pid});
        try out.print("{s} [{c}]\n", .{ e.name[0..e.name_len], e.state });
    };
    // children in pid order (the list is in directory order, so pick the smallest unseen pid each time)
    var last: i32 = 0;
    while (true) {
        var best: ?i32 = null;
        for (all) |e| if (e.ppid == pid and e.pid != skip and e.pid > last and (best == null or e.pid < best.?)) {
            best = e.pid;
        };
        const b = best orelse break;
        try show(out, all, b, depth + 1, skip, pids);
        last = b;
    }
}
