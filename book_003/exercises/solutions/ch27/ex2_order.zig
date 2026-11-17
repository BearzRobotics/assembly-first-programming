//! Exercise 2: in what order do the defers and errdefers run? Predict, then run.
const std = @import("std");

fn say(w: *std.Io.Writer, s: []const u8) void {
    w.print("  {s}\n", .{s}) catch {};
}

fn f(w: *std.Io.Writer, n: u8) !void {
    defer say(w, "d1");
    errdefer say(w, "e1");
    {
        defer say(w, "block d");
        errdefer say(w, "block e");
        if (n == 1) return error.X;
    }
    defer say(w, "d2");
    errdefer say(w, "e2");
    if (n == 2) return error.Y;
    say(w, "end of f");
}

pub fn main(init: std.process.Init) !void {
    var buf: [1024]u8 = undefined;
    var ow = std.Io.File.stdout().writer(init.io, &buf);
    const w = &ow.interface;
    for ([_]u8{ 0, 1, 2 }) |n| {
        try w.print("n = {d}\n", .{n});
        f(w, n) catch |e| try w.print("  error.{s}\n", .{@errorName(e)});
    }
    try w.flush();
}
