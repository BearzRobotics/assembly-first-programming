// Documentation exercise: what is the difference between Allocator.resize and Allocator.remap?
// The doc comments in lib/std/mem/Allocator.zig say: resize may only succeed IN PLACE (same address); remap may relocate.
// We check both against the page allocator, which asks the kernel (mremap) for the work.
const std = @import("std");

pub fn main(init: std.process.Init) !void {
    var buf: [1024]u8 = undefined;
    var fw = std.Io.File.stdout().writer(init.io, &buf);
    const w = &fw.interface;
    defer w.flush() catch {};
    const a = std.heap.page_allocator;
    const p = try a.alloc(u8, 100); // the page allocator hands out whole pages: 4096 bytes are ours
    @memset(p, 0xAB);
    // inside the page: always in place
    try w.print("resize 100 -> 4096 (same page): {}\n", .{a.resize(p, 4096)});
    const q = p.ptr[0..4096];
    // remap to a million bytes: always succeeds, may move; the contents travel with it
    const moved = a.remap(q, 1 << 20);
    const r = moved orelse return error.RemapFailed;
    try w.print("remap 4096 -> 1 MiB succeeded: {}; first byte kept: {}\n", .{ r.len == 1 << 20, r[0] == 0xAB });
    try w.print("a page allocation of 1 MiB has address aligned to 4096: {}\n", .{@intFromPtr(r.ptr) % 4096 == 0});
    a.free(r);
}
