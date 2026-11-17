//! A Zig program using ztimer as a dependency: the Zig interface (a typed error set, a handle, slices), no C involved.
const std = @import("std");
const ztimer = @import("ztimer");

pub fn main(init: std.process.Init) !void {
    var out_buf: [512]u8 = undefined;
    var w = std.Io.File.stdout().writer(init.io, &out_buf);
    const out = &w.interface;

    // The caller owns the memory: here, a buffer on the stack.
    var mem: [ztimer.Timers.memory_size(8)]u8 align(16) = undefined;
    const timers = try ztimer.Timers.init(&mem, 8);

    const names = [_][]const u8{ "connect-timeout", "retry-1", "heartbeat", "retry-2" };
    const deadlines = [_]u64{ 500, 200, 1000, 200 };
    var heartbeat: ztimer.Handle = undefined;
    for (deadlines, 0..) |d, i| {
        const h = try timers.add(d, @ptrFromInt(i + 1)); // the `user` pointer: here just the number of the name (+1: null is a value too)
        if (i == 2) heartbeat = h;
    }
    try out.print("scheduled 4 timers, {d} waiting\n", .{timers.count()});

    try timers.cancel(heartbeat);
    if (timers.cancel(heartbeat)) |_| unreachable else |err| try out.print("cancel it again: error.{s}\n", .{@errorName(err)});

    for ([_]u64{ 100, 250, 600 }) |now| {
        try out.print("at t={d} fired:", .{now});
        var any = false;
        while (timers.pop_expired(now)) |f| {
            any = true;
            try out.print(" {s}", .{names[@intFromPtr(f.user.?) - 1]});
        } else |_| {}
        if (!any) try out.print(" nothing", .{});
        try out.print("\n", .{});
    }
    try out.print("{d} waiting; next deadline: error.{s}\n", .{ timers.count(), if (timers.next_deadline()) |_| "none" else |e| @errorName(e) });
    try out.flush();
}
