//! Independent challenge: a tiny supervisor. Run a command; if it fails, run it again, at most three times in all.
const std = @import("std");
const lib = @import("lib");
const launcher = lib.launcher;

pub fn main(init: std.process.Init) !void {
    var obuf: [1024]u8 = undefined;
    var ow = std.Io.File.stdout().writer(init.io, &obuf);
    const out = &ow.interface;
    defer out.flush() catch {};
    const gpa = init.gpa;

    // the command fails twice and succeeds the third time: its attempt counter lives in a file (argv[1])
    var it = init.minimal.args.iterate();
    _ = it.next();
    const counter = it.next() orelse return error.NoCounterFile;
    const script = try std.fmt.allocPrintSentinel(gpa, "n=$(cat {s} 2>/dev/null || echo 0); echo $((n+1)) > {s}; echo attempt $((n+1)); [ $n -ge 2 ]", .{ counter, counter }, 0);
    defer gpa.free(script);

    var attempt: u32 = 1;
    while (attempt <= 3) : (attempt += 1) {
        const r = try launcher.run(gpa, &.{ "/bin/sh", "-c", script }, &.{}, .{ .timeout_ms = 5000 });
        defer r.deinit(gpa);
        const text = std.mem.trimEnd(u8, r.output, "\n");
        switch (r.outcome) {
            .exited => |code| {
                try out.print("run {d}: {s}; exit {d}\n", .{ attempt, text, code });
                if (code == 0) {
                    try out.print("succeeded after {d} run(s)\n", .{attempt});
                    return;
                }
            },
            else => try out.print("run {d}: abnormal end\n", .{attempt}),
        }
    }
    try out.print("giving up after 3 runs\n", .{});
}
