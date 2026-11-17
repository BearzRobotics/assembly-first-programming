//! uring: read the first N sectors of a file two ways and compare: one pread per sector, and one batch through io_uring
//! (Linux 5.1+; std.os.linux.IoUring in Zig 0.17.1). Prints how many system calls each way made to submit the work.
//!   uring FILE [N]
const std = @import("std");
const sys = @import("sys");
const linux = std.os.linux;

pub fn main(init: std.process.Init) !u8 {
    const io = init.io;
    const arena = init.arena.allocator();
    var obuf: [2048]u8 = undefined;
    var w = std.Io.File.stdout().writer(io, &obuf);
    const out = &w.interface;
    defer out.flush() catch {};
    const argv = try init.minimal.args.toSlice(arena);
    if (argv.len < 2) return 2;
    const n: usize = if (argv.len > 2) try std.fmt.parseInt(usize, argv[2], 10) else 8;

    const fd = try sys.open(argv[1], .{ .ACCMODE = .RDONLY, .CLOEXEC = true }, 0);
    defer sys.close(fd);
    const a = try arena.alloc(u8, n * 512);
    const b = try arena.alloc(u8, n * 512);

    // one system call per sector
    for (0..n) |i| try sys.preadAll(fd, a[i * 512 ..][0..512], i * 512);
    try out.print("pread: {d} sectors, {d} system calls\n", .{ n, n });

    // one submission for all of them
    var ring = linux.IoUring.init(16, 0) catch |e| {
        try out.print("io_uring: {s} (not available here)\n", .{@errorName(e)});
        return 3;
    };
    defer ring.deinit();
    for (0..n) |i| {
        _ = try ring.read(i, fd, .{ .buffer = b[i * 512 ..][0..512] }, i * 512);
    }
    const submitted = try ring.submit_and_wait(@intCast(n));
    var done: usize = 0;
    while (done < n) : (done += 1) {
        const cqe = try ring.copy_cqe();
        if (cqe.res != 512) {
            try out.print("request {d} completed with result {d}\n", .{ cqe.user_data, cqe.res });
            return 1;
        }
    }
    try out.print("io_uring: {d} requests submitted by one io_uring_enter call, all completed\n", .{submitted});
    try out.print("contents identical: {s}\n", .{if (std.mem.eql(u8, a, b)) "yes" else "NO"});
    return 0;
}
