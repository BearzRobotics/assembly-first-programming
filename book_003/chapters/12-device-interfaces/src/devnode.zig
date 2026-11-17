//! devnode: describe device nodes. `devnode PATH...` prints type, major:minor, mode, owner and group (numeric) for each path.
//! `devnode --known` checks the nodes whose numbers the kernel documents (Documentation/admin-guide/devices.txt) against this machine.
const std = @import("std");
const sys = @import("sys");
const linux = std.os.linux;

const Known = struct { path: [:0]const u8, kind: u8, major: u32, minor: u32, what: []const u8 };
const known = [_]Known{
    .{ .path = "/dev/null", .kind = 'c', .major = 1, .minor = 3, .what = "discards writes, reads end-of-file" },
    .{ .path = "/dev/zero", .kind = 'c', .major = 1, .minor = 5, .what = "reads zeros" },
    .{ .path = "/dev/full", .kind = 'c', .major = 1, .minor = 7, .what = "writes fail with ENOSPC" },
    .{ .path = "/dev/random", .kind = 'c', .major = 1, .minor = 8, .what = "random bytes" },
    .{ .path = "/dev/urandom", .kind = 'c', .major = 1, .minor = 9, .what = "random bytes" },
    .{ .path = "/dev/tty", .kind = 'c', .major = 5, .minor = 0, .what = "the controlling terminal of the process" },
    .{ .path = "/dev/ptmx", .kind = 'c', .major = 5, .minor = 2, .what = "opens a new pseudo-terminal master" },
};

fn kindChar(mode: u32) u8 {
    return switch (mode & linux.S.IFMT) {
        linux.S.IFCHR => 'c',
        linux.S.IFBLK => 'b',
        linux.S.IFDIR => 'd',
        linux.S.IFLNK => 'l',
        linux.S.IFREG => '-',
        linux.S.IFIFO => 'p',
        linux.S.IFSOCK => 's',
        else => '?',
    };
}

pub fn main(init: std.process.Init) !u8 {
    const io = init.io;
    const arena = init.arena.allocator();
    var buf: [4096]u8 = undefined;
    var w = std.Io.File.stdout().writer(io, &buf);
    const out = &w.interface;
    defer out.flush() catch {};
    const argv = try init.minimal.args.toSlice(arena);
    var bad: u8 = 0;
    if (argv.len == 2 and std.mem.eql(u8, argv[1], "--known")) {
        for (known) |k| {
            const st = sys.statx(sys.cwd, k.path, false) catch |e| {
                try out.print("{s:<14} {s}\n", .{ k.path, @errorName(e) });
                bad = 1;
                continue;
            };
            const ok = kindChar(st.mode) == k.kind and st.rdev_major == k.major and st.rdev_minor == k.minor;
            if (!ok) bad = 1;
            try out.print("{s:<14} {c} {d}:{d}  {s}  {s}\n", .{ k.path, kindChar(st.mode), st.rdev_major, st.rdev_minor, if (ok) "as documented" else "DIFFERENT", k.what });
        }
        return bad;
    }
    for (argv[1..]) |p| {
        const st = sys.statx(sys.cwd, p, false) catch |e| {
            try out.print("{s}: {s}\n", .{ p, @errorName(e) });
            bad = 1;
            continue;
        };
        const k = kindChar(st.mode);
        if (k == 'c' or k == 'b') try out.print("{s}: {c} {d}:{d} mode {o} owner {d} group {d}\n", .{ p, k, st.rdev_major, st.rdev_minor, st.mode & 0o7777, st.uid, st.gid }) else try out.print("{s}: {c} (not a device node) mode {o}\n", .{ p, k, st.mode & 0o7777 });
    }
    return bad;
}
