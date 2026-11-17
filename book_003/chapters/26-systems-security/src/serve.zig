//! serve: read a file for a "web request". The request path is untrusted input.
//!   serve ROOT PATH naive    join ROOT and PATH, open the result.            (the textbook mistake)
//!   serve ROOT PATH safe     open PATH relative to a descriptor for ROOT, with openat2(RESOLVE_BENEATH): the kernel refuses to leave ROOT.
const std = @import("std");
const linux = std.os.linux;

const OpenHow = extern struct { flags: u64, mode: u64, resolve: u64 };
const RESOLVE_NO_MAGICLINKS = 0x02;
const RESOLVE_BENEATH = 0x08;

fn errName(rc: usize) []const u8 {
    return @tagName(linux.errno(rc));
}

pub fn main(init: std.process.Init) !void {
    const gpa = init.arena.allocator();
    const io = init.io;
    var args = init.minimal.args.iterate();
    _ = args.next();
    const root = args.next() orelse return error.Usage;
    const req = args.next() orelse return error.Usage;
    const mode = args.next() orelse "safe";
    var buf: [4096]u8 = undefined;
    var w = std.Io.File.stdout().writer(io, &buf);
    const out = &w.interface;

    var fd: usize = undefined;
    if (std.mem.eql(u8, mode, "naive")) {
        const path = try std.fmt.allocPrintSentinel(gpa, "{s}/{s}", .{ root, req }, 0);
        fd = linux.open(path, .{ .ACCMODE = .RDONLY }, 0);
    } else {
        const rootz = try gpa.dupeSentinel(u8, root, 0);
        const dirfd = linux.open(rootz, .{ .ACCMODE = .RDONLY, .DIRECTORY = true }, 0);
        if (linux.errno(dirfd) != .SUCCESS) {
            try out.print("cannot open the root: {s}\n", .{errName(dirfd)});
            try out.flush();
            std.process.exit(1);
        }
        const reqz = try gpa.dupeSentinel(u8, req, 0);
        const how = OpenHow{ .flags = 0, .mode = 0, .resolve = RESOLVE_BENEATH | RESOLVE_NO_MAGICLINKS };
        fd = linux.syscall4(.openat2, dirfd, @intFromPtr(reqz.ptr), @intFromPtr(&how), @sizeOf(OpenHow));
    }
    if (linux.errno(fd) != .SUCCESS) {
        try out.print("{s}: refused ({s})\n", .{ req, errName(fd) });
        try out.flush();
        std.process.exit(1);
    }
    var data: [512]u8 = undefined;
    const n = linux.read(@intCast(fd), &data, data.len);
    try out.print("{s}: {s}", .{ req, data[0..n] });
    try out.flush();
}
