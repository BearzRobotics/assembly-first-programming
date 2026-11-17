//! launch [-t MS] COMMAND [ARG...]   run a program, show its output and how it ended.
const std = @import("std");
const lib = @import("lib");
const launcher = lib.launcher;

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const gpa = init.gpa;
    var obuf: [4096]u8 = undefined;
    var ow = std.Io.File.stdout().writer(io, &obuf);
    const out = &ow.interface;
    defer out.flush() catch {};

    var it = init.minimal.args.iterate();
    _ = it.next(); // our own name
    var argv: std.ArrayList([:0]const u8) = .empty;
    defer argv.deinit(gpa);
    var timeout: ?u32 = null;
    while (it.next()) |a| {
        if (argv.items.len == 0 and std.mem.eql(u8, a, "-t")) {
            const v = it.next() orelse return usage(out);
            timeout = std.fmt.parseInt(u32, v, 10) catch return usage(out);
        } else try argv.append(gpa, a);
    }
    if (argv.items.len == 0) return usage(out);

    const path = init.environ_map.get("PATH") orelse "/usr/bin:/bin";
    const exe = (try launcher.resolve(gpa, argv.items[0], path)) orelse {
        try out.print("launch: {s}: not found\n", .{argv.items[0]});
        return;
    };
    defer gpa.free(exe);
    argv.items[0] = exe;

    var env: std.ArrayList([:0]const u8) = .empty;
    defer {
        for (env.items) |e| gpa.free(e);
        env.deinit(gpa);
    }
    for (init.environ_map.keys(), init.environ_map.values()) |k, v|
        try env.append(gpa, try std.fmt.allocPrintSentinel(gpa, "{s}={s}", .{ k, v }, 0));

    const r = try launcher.run(gpa, argv.items, env.items, .{ .timeout_ms = timeout });
    defer r.deinit(gpa);

    var lines = std.mem.splitScalar(u8, std.mem.trimEnd(u8, r.output, "\n"), '\n');
    if (r.output.len > 0) while (lines.next()) |l| try out.print("| {s}\n", .{l});
    switch (r.outcome) {
        .exited => |c| try out.print("exited with status {d}\n", .{c}),
        .signaled => |s| try out.print("killed by signal {d}\n", .{s}),
        .timed_out => try out.print("timed out, killed\n", .{}),
    }
}

fn usage(out: *std.Io.Writer) !void {
    try out.print("usage: launch [-t MS] COMMAND [ARG...]\n", .{});
}
