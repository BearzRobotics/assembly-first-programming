//! mounts: read /proc/self/mountinfo (or a file given as argument) and print the mount table in a readable form.
//! The line format is documented in proc_pid_mountinfo(5): a fixed part, optional fields up to a lone `-`, then
//! the file-system type, the mount source and the super-block options.
const std = @import("std");
const sys = @import("sys");

const Mount = struct { id: []const u8, parent: []const u8, dev: []const u8, root: []const u8, point: []const u8, opts: []const u8, fstype: []const u8, source: []const u8 };

/// Parse one line, or null if it is not a mountinfo line.
pub fn parseLine(line: []const u8) ?Mount {
    var it = std.mem.tokenizeScalar(u8, line, ' ');
    const id = it.next() orelse return null;
    const parent = it.next() orelse return null;
    const dev = it.next() orelse return null;
    const root = it.next() orelse return null;
    const point = it.next() orelse return null;
    const opts = it.next() orelse return null;
    while (it.next()) |f| if (std.mem.eql(u8, f, "-")) break else {}; // skip the optional fields
    const fstype = it.next() orelse return null;
    const source = it.next() orelse return null;
    return .{ .id = id, .parent = parent, .dev = dev, .root = root, .point = point, .opts = opts, .fstype = fstype, .source = source };
}

/// File systems that do not store files on a block device: the "virtual filesystems" of the chapter.
pub fn isVirtual(fstype: []const u8) bool {
    const names = [_][]const u8{ "proc", "sysfs", "tmpfs", "devtmpfs", "devpts", "cgroup", "cgroup2", "securityfs", "debugfs", "tracefs", "pstore", "mqueue", "hugetlbfs", "configfs", "fusectl", "bpf", "autofs", "binfmt_misc", "overlay", "efivarfs", "nsfs", "ramfs", "rpc_pipefs", "selinuxfs", "squashfs_virtual" };
    for (names) |n| if (std.mem.eql(u8, n, fstype)) return true;
    return false;
}

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const arena = init.arena.allocator();
    var buf: [4096]u8 = undefined;
    var w = std.Io.File.stdout().writer(io, &buf);
    const out = &w.interface;
    defer out.flush() catch {};

    const args = try init.minimal.args.toSlice(arena);
    const path: [:0]const u8 = if (args.len > 1) args[1] else "/proc/self/mountinfo";
    const text = try sys.readFileAlloc(arena, path, 1 << 22);
    var real: usize = 0;
    var virt: usize = 0;
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |line| {
        const m = parseLine(line) orelse continue;
        const v = isVirtual(m.fstype);
        if (v) virt += 1 else real += 1;
        try out.print("{s:<9} {s:<8} {s}\n", .{ if (v) "virtual" else "stored", m.fstype, m.point });
    }
    try out.print("{d} stored, {d} virtual\n", .{ real, virt });
}

test "parse a mountinfo line with optional fields" {
    const m = parseLine("36 35 98:0 /mnt1 /mnt2 rw,noatime master:1 shared:2 - ext3 /dev/root rw,errors=continue").?;
    try std.testing.expectEqualStrings("/mnt2", m.point);
    try std.testing.expectEqualStrings("ext3", m.fstype);
    try std.testing.expectEqualStrings("/dev/root", m.source);
    try std.testing.expect(!isVirtual(m.fstype));
    try std.testing.expect(isVirtual("proc"));
}
