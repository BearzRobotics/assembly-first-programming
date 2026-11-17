//! Lab 4: what an allocator costs in system calls. `perflab alloc NAME` allocates 1,000 objects of 64 bytes
//! between two marker lines on standard error; `memcalls.sh` counts the memory system calls between the markers.
const std = @import("std");
const linux = std.os.linux;
const Writer = std.Io.Writer;

fn mark(s: []const u8) void {
    _ = linux.write(2, s.ptr, s.len);
}

fn work(a: std.mem.Allocator, keep: *[1000][]u8) !void {
    for (keep) |*slot| slot.* = try a.alloc(u8, 64);
}

pub fn run(w: *Writer, alloc: std.mem.Allocator, args: []const []const u8) !void {
    _ = alloc;
    if (args.len < 1) return error.MissingAllocatorName;
    const name = args[0];
    var keep: [1000][]u8 = undefined;

    if (std.mem.eql(u8, name, "page")) {
        const a = std.heap.page_allocator;
        mark("BEGIN\n");
        try work(a, &keep);
        mark("END\n");
        for (keep) |s| a.free(s);
    } else if (std.mem.eql(u8, name, "arena")) {
        var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
        defer arena.deinit();
        mark("BEGIN\n");
        try work(arena.allocator(), &keep);
        mark("END\n");
    } else if (std.mem.eql(u8, name, "fixed")) {
        var buf: [1000 * 64]u8 = undefined;
        var fba = std.heap.FixedBufferAllocator.init(&buf);
        mark("BEGIN\n");
        try work(fba.allocator(), &keep);
        mark("END\n");
    } else if (std.mem.eql(u8, name, "smp")) {
        const a = std.heap.smp_allocator;
        mark("BEGIN\n");
        try work(a, &keep);
        mark("END\n");
        for (keep) |s| a.free(s);
    } else if (std.mem.eql(u8, name, "debug")) {
        var dbg: std.heap.DebugAllocator(.{}) = .init;
        defer _ = dbg.deinit();
        const a = dbg.allocator();
        mark("BEGIN\n");
        try work(a, &keep);
        mark("END\n");
        for (keep) |s| a.free(s);
    } else return error.UnknownAllocator;
    try w.print("{s}: allocated 1000 objects of 64 bytes\n", .{name});
}
