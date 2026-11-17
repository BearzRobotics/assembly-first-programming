//! directio: what O_DIRECT demands. It bypasses the page cache, so the kernel hands your memory to the device: the buffer
//! address, the file offset and the length must be multiples of the device's logical block size (open(2), "O_DIRECT").
//!   directio FILE      writes and reads a 4096-byte aligned block, then tries three misaligned requests
const std = @import("std");
const sys = @import("sys");

pub fn main(init: std.process.Init) !u8 {
    const io = init.io;
    const arena = init.arena.allocator();
    var buf: [4096]u8 = undefined;
    var w = std.Io.File.stdout().writer(io, &buf);
    const out = &w.interface;
    defer out.flush() catch {};
    const argv = try init.minimal.args.toSlice(arena);
    const path: [:0]const u8 = if (argv.len > 1) argv[1] else "out/direct.dat";

    const fd = sys.open(path, .{ .ACCMODE = .RDWR, .CREAT = true, .TRUNC = true, .DIRECT = true, .CLOEXEC = true }, 0o600) catch |e| {
        try out.print("open with O_DIRECT: {s} (this file system does not support it)\n", .{@errorName(e)});
        return 3;
    };
    defer {
        sys.close(fd);
        sys.unlink(path) catch {};
    }
    const mem = try arena.alignedAlloc(u8, .fromByteUnits(4096), 8192);
    @memset(mem, 0xAB);
    try out.print("aligned write of 4096 bytes at offset 0: ", .{});
    if (sys.pwrite(fd, mem[0..4096], 0)) |n| try out.print("{d} bytes\n", .{n}) else |e| try out.print("{s}\n", .{@errorName(e)});
    try out.print("aligned read of 4096 bytes at offset 0: ", .{});
    @memset(mem, 0);
    if (sys.pread(fd, mem[0..4096], 0)) |n| try out.print("{d} bytes, first byte {x}\n", .{ n, mem[0] }) else |e| try out.print("{s}\n", .{@errorName(e)});
    try out.print("read of 4096 bytes at offset 100 (misaligned offset): ", .{});
    if (sys.pread(fd, mem[0..4096], 100)) |n| try out.print("{d} bytes\n", .{n}) else |e| try out.print("{s}\n", .{@errorName(e)});
    try out.print("read of 100 bytes at offset 0 (misaligned length): ", .{});
    if (sys.pread(fd, mem[0..100], 0)) |n| try out.print("{d} bytes\n", .{n}) else |e| try out.print("{s}\n", .{@errorName(e)});
    try out.print("read of 4096 bytes into a buffer at address+1 (misaligned memory): ", .{});
    if (sys.pread(fd, mem[1..4097], 0)) |n| try out.print("{d} bytes\n", .{n}) else |e| try out.print("{s}\n", .{@errorName(e)});
    return 0;
}
