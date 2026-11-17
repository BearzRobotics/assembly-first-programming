//! fault: one program, many ways to fail. `fault NAME [N]` does exactly one of them. Chapter 29 debugs each.
const std = @import("std");

/// The failures, in the order the chapter meets them.
const Scenario = enum { ok, index, overflow, unwrap, unreach, divzero, explicit, segv, uaf, doublefree, leak, recurse, doublefree_kept, trace };

// A noinline function with a runtime argument: the optimizer cannot see through it, so the failure really happens.
noinline fn at(items: []const u32, i: usize) u32 {
    return items[i];
}

noinline fn add_one(x: u8) u8 {
    return x + 1;
}

noinline fn first_even(items: []const u32) ?u32 {
    for (items) |v| if (v % 2 == 0) return v;
    return null;
}

noinline fn divide(a: u32, b: u32) u32 {
    return a / b;
}

noinline fn recurse(n: usize) usize {
    var pad: [64]u8 = undefined;
    pad[n % 64] = @truncate(n);
    return recurse(n + 1) + pad[n % 64];
}

pub fn main(init: std.process.Init) !void {
    var it = std.process.Args.Iterator.init(init.minimal.args);
    _ = it.next();
    const name = it.next() orelse "ok";
    const arg: usize = if (it.next()) |s| try std.fmt.parseInt(usize, s, 10) else 7;
    const sc = std.meta.stringToEnum(Scenario, name) orelse {
        std.debug.print("unknown scenario '{s}'\n", .{name});
        std.process.exit(2);
    };
    const data = [_]u32{ 1, 3, 5, 7 };
    const gpa = init.gpa;
    switch (sc) {
        .ok => std.debug.print("ok\n", .{}),
        .index => std.debug.print("value {d}\n", .{at(&data, arg)}),
        .overflow => std.debug.print("value {d}\n", .{add_one(@intCast(arg + 248))}),
        .unwrap => std.debug.print("value {d}\n", .{first_even(&data).?}),
        .unreach => {
            if (arg > 3) unreachable;
            std.debug.print("not reached\n", .{});
        },
        .divzero => std.debug.print("value {d}\n", .{divide(10, @intCast(arg - 7))}),
        .explicit => @panic("bad state"),
        .segv => {
            const p: *allowzero volatile u8 = @ptrFromInt(arg - 7);
            std.debug.print("value {d}\n", .{p.*});
        },
        .uaf => {
            var da: std.heap.DebugAllocator(.{}) = .init;
            const a = da.allocator();
            const p = try a.alloc(u32, 4);
            p[0] = 42;
            a.free(p);
            std.debug.print("after free: {x}\n", .{p[0]});
            _ = da.deinit();
        },
        .doublefree => {
            var da: std.heap.DebugAllocator(.{}) = .init;
            const a = da.allocator();
            const p = try a.alloc(u32, 4);
            a.free(p);
            a.free(p);
        },
        .leak => {
            var da: std.heap.DebugAllocator(.{}) = .init;
            const a = da.allocator();
            _ = try a.alloc(u8, 100);
            const r = da.deinit();
            std.debug.print("deinit says {s}\n", .{@tagName(r)});
        },
        .recurse => std.debug.print("{d}\n", .{recurse(0)}),
        .doublefree_kept => {
            // the debugging configuration of section 29.5: freed memory is kept mapped and every allocation is remembered
            var da: std.heap.DebugAllocator(.{ .never_unmap = true, .retain_metadata = true }) = .init;
            const a = da.allocator();
            const p = try a.alloc(u32, 4);
            a.free(p);
            a.free(p);
        },
        .trace => {
            std.debug.dumpCurrentStackTrace(.{}); // print where we are, and carry on
            std.debug.print("still running\n", .{});
        },
    }
    _ = gpa;
}
