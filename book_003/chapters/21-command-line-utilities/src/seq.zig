//! seq [-s SEP] [-w] [FIRST [INCR]] LAST: print the integers from FIRST (default 1) to LAST in steps of INCR (default 1).
//! Whole numbers only (GNU seq also takes decimals and -f formats). Negative numbers look like options, so this tool does
//! its own tiny argument loop: a word that starts with '-' followed by a digit is a number (that is also what GNU does).
const std = @import("std");
const zu = @import("zu.zig");
const cli = zu.cli;
const sys = zu.sys;

fn isNumber(s: []const u8) bool {
    return s.len > 1 and s[0] == '-' and (std.ascii.isDigit(s[1]) or s[1] == '.');
}

fn bad(what: []const u8, arg: []const u8) u8 {
    sys.eprint("seq: {s}: '{s}'\nTry 'seq --help' for more information.\n", .{ what, arg });
    return 1;
}

pub fn run(ctx: *zu.Ctx) u8 {
    var sep: []const u8 = "\n";
    var equal = false;
    var nums: std.ArrayList(cli.Arg) = .empty;
    var i: usize = 0;
    var ended = false;
    while (i < ctx.args.len) : (i += 1) {
        const a = ctx.args[i];
        if (ended or a.len < 2 or a[0] != '-' or isNumber(a)) {
            nums.append(ctx.arena, a) catch return 1;
        } else if (std.mem.eql(u8, a, "--")) {
            ended = true;
        } else if (std.mem.eql(u8, a, "-w") or std.mem.eql(u8, a, "--equal-width")) {
            equal = true;
        } else if (std.mem.eql(u8, a, "-s") or std.mem.eql(u8, a, "--separator")) {
            i += 1;
            if (i >= ctx.args.len) {
                sys.eprint("seq: option requires an argument -- 's'\nTry 'seq --help' for more information.\n", .{});
                return 1;
            }
            sep = ctx.args[i];
        } else if (std.mem.startsWith(u8, a, "-s")) {
            sep = a[2..];
        } else if (std.mem.startsWith(u8, a, "--separator=")) {
            sep = a["--separator=".len..];
        } else if (std.mem.eql(u8, a, "--help")) {
            ctx.out.write("usage: seq [-s SEP] [-w] [FIRST [INCR]] LAST\n");
            return 0;
        } else {
            sys.eprint("seq: invalid option -- '{c}'\nTry 'seq --help' for more information.\n", .{a[1]});
            return 1;
        }
    }
    if (nums.items.len == 0) {
        sys.eprint("seq: missing operand\nTry 'seq --help' for more information.\n", .{});
        return 1;
    }
    if (nums.items.len > 3) {
        sys.eprint("seq: extra operand '{s}'\nTry 'seq --help' for more information.\n", .{nums.items[3]});
        return 1;
    }
    var v: [3]i64 = .{ 1, 1, 1 }; // first, incr, last
    const slots: [3][3]usize = .{ .{ 2, 0, 0 }, .{ 0, 2, 0 }, .{ 0, 1, 2 } };
    for (nums.items, 0..) |a, k| {
        const x = std.fmt.parseInt(i64, if (a.len > 0 and a[0] == '+') a[1..] else a, 10) catch return bad("invalid floating point argument", a);
        const slot = slots[nums.items.len - 1][k];
        v[slot] = x;
        if (slot == 1 and x == 0) return bad("invalid Zero increment value", a); // checked as soon as it is read, before LAST
    }
    const first = v[0];
    const incr = v[1];
    const last = v[2];

    var width: usize = 0;
    if (equal) {
        var b1: [24]u8 = undefined;
        var b2: [24]u8 = undefined;
        width = @max((std.fmt.bufPrint(&b1, "{d}", .{first}) catch unreachable).len, (std.fmt.bufPrint(&b2, "{d}", .{last}) catch unreachable).len);
    }
    var x = first;
    var any = false;
    while (if (incr > 0) x <= last else x >= last) {
        if (any) ctx.out.write(sep);
        any = true;
        var tmp: [24]u8 = undefined;
        const s = std.fmt.bufPrint(&tmp, "{d}", .{@abs(x)}) catch unreachable;
        if (x < 0) ctx.out.byte('-');
        const digits_width = if (x < 0) width -| 1 else width;
        var pad = digits_width -| s.len;
        while (pad > 0) : (pad -= 1) ctx.out.byte('0');
        ctx.out.write(s);
        x = std.math.add(i64, x, incr) catch break;
    }
    if (any) ctx.out.byte('\n');
    return 0;
}
