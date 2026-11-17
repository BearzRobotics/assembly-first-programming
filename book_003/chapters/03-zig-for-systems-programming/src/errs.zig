// 3.3: errors are values. A function lists what can go wrong in its return type; `try` passes an error up, `catch` handles it,
// `errdefer` cleans up only on the error path. usage: errs | errs fail
const std = @import("std");
const pr = @import("pr.zig");

const ParseError = error{ Empty, BadDigit, TooBig };

fn parse(s: []const u8) ParseError!u8 {
    if (s.len == 0) return error.Empty;
    var v: u32 = 0;
    for (s) |c| {
        if (c < '0' or c > '9') return error.BadDigit;
        v = v * 10 + (c - '0');
        if (v > 255) return error.TooBig;
    }
    return @intCast(v);
}

var cleanups: u32 = 0;

fn pair(a: []const u8, b: []const u8) ParseError!u16 {
    const x = try parse(a); // an error here returns before the errdefer below is registered
    errdefer cleanups += 1; // runs only if a LATER statement returns an error
    const y = try parse(b);
    return @as(u16, x) * 256 + y;
}

pub fn main(init: std.process.Init) !void {
    for ([_][]const u8{ "7", "", "12a", "300" }) |s| {
        if (parse(s)) |v| {
            pr.print("parse(\"{s}\") = {d}\n", .{ s, v });
        } else |e| pr.print("parse(\"{s}\") failed: {s}\n", .{ s, @errorName(e) });
    }
    const code = parse("x") catch |e| switch (e) { // the compiler checks that every error of the set is handled
        error.Empty => 0,
        error.BadDigit => 1,
        error.TooBig => 2,
    };
    pr.print("switch on the error: {d}\n", .{code});

    _ = pair("1", "2") catch {};
    _ = pair("1", "x") catch {};
    _ = pair("z", "2") catch {};
    pr.print("errdefer ran {d} time(s) in three calls\n", .{cleanups});
    pr.print("sizes: ParseError {d} byte(s), ParseError!u8 {d} bytes\n", .{ @sizeOf(ParseError), @sizeOf(ParseError!u8) });

    var it = std.process.Args.Iterator.init(init.minimal.args);
    _ = it.next();
    if (it.next()) |arg| if (std.mem.eql(u8, arg, "fail")) return error.Demo; // an error escaping main: message, non-zero exit
}
