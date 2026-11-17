// 3.2: there is no hidden allocator. Anything that needs memory takes a std.mem.Allocator parameter, so the caller chooses
// where the memory comes from and who frees it. usage: alloc none|pages|arena|fixed|list|leak
const std = @import("std");
const pr = @import("pr.zig");

pub fn main(init: std.process.Init) !void {
    var it = std.process.Args.Iterator.init(init.minimal.args);
    _ = it.next();
    const mode = it.next() orelse return error.Usage;

    if (std.mem.eql(u8, mode, "none")) {
        pr.print("no allocation\n", .{});
    } else if (std.mem.eql(u8, mode, "pages")) {
        // the page allocator asks the kernel (mmap) for every allocation, rounded up to whole pages
        const a = std.heap.page_allocator;
        for (0..3) |_| {
            const p = try a.alloc(u8, 100);
            defer a.free(p);
            p[0] = 1;
        }
        pr.print("3 allocations of 100 bytes from the page allocator\n", .{});
    } else if (std.mem.eql(u8, mode, "arena")) {
        // an arena takes big blocks from its parent and hands out pieces; everything is released at once
        var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
        defer arena.deinit();
        const a = arena.allocator();
        for (0..100) |_| {
            const p = try a.alloc(u8, 100);
            p[0] = 1;
        }
        pr.print("100 allocations of 100 bytes from an arena\n", .{});
    } else if (std.mem.eql(u8, mode, "fixed")) {
        // a fixed buffer on the stack: no system call at all, and it says so when it is full
        var storage: [1024]u8 = undefined;
        var fba: std.heap.FixedBufferAllocator = .init(&storage);
        const a = fba.allocator();
        _ = try a.alloc(u8, 600);
        if (a.alloc(u8, 600)) |_| {
            pr.print("second allocation succeeded?\n", .{});
        } else |e| pr.print("fixed buffer of 1024 bytes: 600 ok, then 600 more: error.{s}\n", .{@errorName(e)});
    } else if (std.mem.eql(u8, mode, "list")) {
        // a growable array; the allocator is passed to every call that may grow it
        const gpa = init.gpa;
        var list: std.ArrayList(u32) = .empty;
        defer list.deinit(gpa);
        for (0..10) |i| try list.append(gpa, @intCast(i * i));
        var sum: u32 = 0;
        for (list.items) |v| sum += v;
        pr.print("10 squares, sum {d}, capacity grew to at least {d}\n", .{ sum, @as(usize, if (list.capacity >= 10) 10 else 0) });
    } else if (std.mem.eql(u8, mode, "leak")) {
        // the debug allocator remembers every allocation; deinit tells you what was never freed
        var dbg: std.heap.DebugAllocator(.{}) = .init;
        const a = dbg.allocator();
        const forgotten = try a.alloc(u8, 64);
        forgotten[0] = 1; // never freed
        const verdict = dbg.deinit();
        pr.print("DebugAllocator.deinit() says: {s}\n", .{@tagName(verdict)});
    } else return error.Usage;
}
