//! Exercise 4: system calls spent on 10,000 allocations of 16 bytes. Markers on standard error delimit the allocating part.
const std = @import("std");
const linux = std.os.linux;

fn mark(s: []const u8) void {
    _ = linux.write(2, s.ptr, s.len);
}

fn work(a: std.mem.Allocator) !void {
    for (0..10_000) |_| _ = try a.alloc(u8, 16);
}

pub fn main(init: std.process.Init) !void {
    var it = init.minimal.args.iterate();
    _ = it.next();
    const which = it.next().?;
    if (std.mem.eql(u8, which, "page")) {
        mark("BEGIN\n");
        try work(std.heap.page_allocator);
        mark("END\n");
    } else if (std.mem.eql(u8, which, "arena")) {
        var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
        defer arena.deinit();
        mark("BEGIN\n");
        try work(arena.allocator());
        mark("END\n");
    } else {
        var buf: [10_000 * 16]u8 = undefined;
        var fba = std.heap.FixedBufferAllocator.init(&buf);
        mark("BEGIN\n");
        try work(fba.allocator());
        mark("END\n");
    }
}
