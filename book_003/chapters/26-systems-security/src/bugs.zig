//! The same five mistakes in three build modes: what Zig's safety checks catch (Debug, ReleaseSafe) and what they do not (ReleaseFast).
//! Every case reads its input from the command line, so the compiler cannot see the mistake at compile time.
const std = @import("std");

/// two fields side by side in memory: `extern` makes the layout the C layout, in order
const Account = extern struct {
    name: [8]u8,
    admin: u32,
};

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    var args = init.minimal.args.iterate();
    _ = args.next();
    const which = args.next() orelse "";
    const n_text = args.next() orelse "0";
    const n = try std.fmt.parseInt(usize, n_text, 10);
    var obuf: [256]u8 = undefined;
    var w = std.Io.File.stdout().writer(io, &obuf);
    const out = &w.interface;

    if (std.mem.eql(u8, which, "oob")) {
        // write one element too far: index 8 of an 8-byte array that sits in front of `admin`
        var acct: Account = .{ .name = @splat('x'), .admin = 0 };
        const p: *volatile Account = &acct;
        p.name[n] = 1;
        try out.print("admin = {d}\n", .{p.admin});
    } else if (std.mem.eql(u8, which, "overflow")) {
        var x: u8 = 250;
        x += @as(u8, @intCast(n));
        try out.print("x = {d}\n", .{x});
    } else if (std.mem.eql(u8, which, "wrap")) {
        // the same sum, but the program says what it means: wrap-around, saturation, or an overflow flag
        const x: u8 = 250;
        const add: u8 = @intCast(n);
        const r = @addWithOverflow(x, add);
        try out.print("wrapping {d}, saturating {d}, overflow flag {d}\n", .{ x +% add, x +| add, r[1] });
    } else if (std.mem.eql(u8, which, "uaf")) {
        const gpa = std.heap.page_allocator;
        const buf = try gpa.alloc(u8, 4096);
        @memset(buf, 7);
        gpa.free(buf);
        const p: *volatile u8 = &buf[n]; // use after free: the page has been given back
        try out.print("read {d}\n", .{p.*});
    } else if (std.mem.eql(u8, which, "double-free")) {
        var dbg: std.heap.DebugAllocator(.{}) = .init;
        const gpa = dbg.allocator();
        const keep = try gpa.alloc(u8, 16); // a neighbour in the same page keeps the allocator's bookkeeping alive
        const buf = try gpa.alloc(u8, 16);
        gpa.free(buf);
        if (n > 0) gpa.free(buf);
        gpa.free(keep);
        try out.print("freed {d} time(s); leaks: {s}\n", .{ 1 + @as(usize, @intFromBool(n > 0)), @tagName(dbg.deinit()) });
    } else if (std.mem.eql(u8, which, "leak")) {
        var dbg: std.heap.DebugAllocator(.{}) = .init;
        const gpa = dbg.allocator();
        _ = try gpa.alloc(u8, 16);
        try out.print("leaks: {s}\n", .{@tagName(dbg.deinit())});
    } else {
        try out.print("usage: bugs oob|overflow|wrap|uaf|double-free|leak N\n", .{});
    }
    try out.flush();
}
