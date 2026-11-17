//! devperm: can this process open a file for reading and for writing, and WHY? `devperm PATH...` applies the classic rule
//! (owner, then group, then other: the first class that matches decides; root passes) to the file's mode and the process's
//! user and groups, then asks the kernel (faccessat2) and prints both answers. They disagree when something other than the
//! mode bits decides: an ACL (the "+" in `ls -l`, which desktop sessions use for /dev/kvm and sound devices), a read-only
//! mount, or capabilities.
const std = @import("std");
const sys = @import("sys");
const linux = std.os.linux;

const Ids = struct { uid: u32, gid: u32, groups: []u32 };

fn readIds(arena: std.mem.Allocator) !Ids {
    const text = try sys.readFileAlloc(arena, "/proc/self/status", 1 << 16);
    var ids: Ids = .{ .uid = 0, .gid = 0, .groups = &.{} };
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |l| {
        if (std.mem.startsWith(u8, l, "Uid:")) {
            var it = std.mem.tokenizeAny(u8, l[4..], "\t ");
            _ = it.next(); // real
            ids.uid = try std.fmt.parseInt(u32, it.next().?, 10); // effective
        } else if (std.mem.startsWith(u8, l, "Gid:")) {
            var it = std.mem.tokenizeAny(u8, l[4..], "\t ");
            _ = it.next();
            ids.gid = try std.fmt.parseInt(u32, it.next().?, 10);
        } else if (std.mem.startsWith(u8, l, "Groups:")) {
            var list: std.ArrayList(u32) = .empty;
            var it = std.mem.tokenizeAny(u8, l[7..], "\t ");
            while (it.next()) |g| try list.append(arena, try std.fmt.parseInt(u32, g, 10));
            ids.groups = try list.toOwnedSlice(arena);
        }
    }
    return ids;
}

const Verdict = struct { allowed: bool, why: []const u8 };

/// The classic Unix decision for one access bit (4 read, 2 write, 1 execute). Ignores ACLs and capabilities on purpose.
fn byMode(ids: Ids, st: sys.Stat, bit: u32) Verdict {
    if (ids.uid == 0) return .{ .allowed = true, .why = "root" };
    if (st.uid == ids.uid) return .{ .allowed = st.mode & (bit << 6) != 0, .why = "owner bits" };
    var in_group = st.gid == ids.gid;
    for (ids.groups) |g| if (g == st.gid) {
        in_group = true;
    };
    if (in_group) return .{ .allowed = st.mode & (bit << 3) != 0, .why = "group bits" };
    return .{ .allowed = st.mode & bit != 0, .why = "other bits" };
}

fn kernelSays(p: [:0]const u8, mode: usize) bool {
    return linux.errno(linux.faccessat(sys.cwd, p.ptr, @intCast(mode), 0)) == .SUCCESS;
}

pub fn main(init: std.process.Init) !u8 {
    const io = init.io;
    const arena = init.arena.allocator();
    var buf: [4096]u8 = undefined;
    var w = std.Io.File.stdout().writer(io, &buf);
    const out = &w.interface;
    defer out.flush() catch {};
    const argv = try init.minimal.args.toSlice(arena);
    const ids = try readIds(arena);
    var disagree: u8 = 0;
    for (argv[1..]) |p| {
        const st = sys.statx(sys.cwd, p, true) catch |e| {
            try out.print("{s}: {s}\n", .{ p, @errorName(e) });
            continue;
        };
        const r = byMode(ids, st, 4);
        const wv = byMode(ids, st, 2);
        const kr = kernelSays(p, 4);
        const kw = kernelSays(p, 2);
        try out.print("{s}: mode {o} owner {d} group {d}\n", .{ p, st.mode & 0o7777, st.uid, st.gid });
        try out.print("  read:  mode bits say {s} ({s}); the kernel says {s}\n", .{ if (r.allowed) "yes" else "no", r.why, if (kr) "yes" else "no" });
        try out.print("  write: mode bits say {s} ({s}); the kernel says {s}\n", .{ if (wv.allowed) "yes" else "no", wv.why, if (kw) "yes" else "no" });
        if (r.allowed != kr or wv.allowed != kw) {
            try out.print("  the answers differ: something besides the mode bits decides (an ACL? a read-only mount?)\n", .{});
            disagree = 1;
        }
    }
    return disagree;
}
