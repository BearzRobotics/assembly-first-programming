// Chapter 16: Zig's file API takes the I/O interface explicitly (as the allocator was explicit in Chapter 14).
const std = @import("std");
pub fn main() !void {
    var threaded: std.Io.Threaded = .init_single_threaded;
    const io = threaded.io();
    const dir = std.Io.Dir.cwd();
    const path = "/tmp/ch16_zig.txt";
    var data: [10000]u8 = undefined;
    for (&data, 0..) |*b, i| b.* = 'a' + @as(u8, @intCast(i % 26));
    try dir.writeFile(io, .{ .sub_path = path, .data = &data });
    const alloc = std.heap.page_allocator;
    const back = try dir.readFileAlloc(io, path, alloc, .limited(1 << 20));
    std.debug.print("Zig: read back {} bytes with readFileAlloc\n", .{back.len});
    if (dir.openFile(io, "/no/such/file", .{})) |_| {
        std.debug.print("Zig: opened?!\n", .{});
    } else |err| {
        std.debug.print("Zig: openFile(\"/no/such/file\") -> error.{s}\n", .{@errorName(err)});
    }
}
