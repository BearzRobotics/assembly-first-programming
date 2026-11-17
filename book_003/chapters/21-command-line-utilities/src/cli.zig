//! Option parsing in the style of GNU getopt_long, small enough to read in one sitting.
//!
//! The rules (the ones the coreutils follow):
//!   -abc         a cluster of short options; -n5 and -n 5 both give option n the argument 5
//!   --lines=5    a long option; --lines 5 also works; a unique prefix (--li) is enough
//!   --           ends the options; everything after it is an operand
//!   -            alone is an operand (standard input)
//!   operands and options may be mixed (GNU "permutation"): `tool file -n 3` works
const std = @import("std");
const sys = @import("sys.zig");

pub const Arg = [:0]const u8;

pub const Spec = struct {
    short: u8 = 0,
    long: []const u8 = "",
    arg: bool = false, // takes an argument
};

pub const Event = union(enum) {
    opt: struct { idx: usize, arg: []const u8 },
    operand: Arg,
};

pub const Parser = struct {
    tool: []const u8,
    specs: []const Spec,
    args: []const Arg,
    i: usize = 0,
    cluster: []const u8 = "",
    only_operands: bool = false,

    fn usageHint(p: *const Parser) void {
        sys.eprint("Try '{s} --help' for more information.\n", .{p.tool});
    }

    pub fn next(p: *Parser) error{Usage}!?Event {
        if (p.cluster.len > 0) {
            const c = p.cluster[0];
            const rest = p.cluster[1..];
            p.cluster = "";
            for (p.specs, 0..) |s, idx| {
                if (s.short != c) continue;
                if (!s.arg) {
                    p.cluster = rest;
                    return .{ .opt = .{ .idx = idx, .arg = "" } };
                }
                if (rest.len > 0) return .{ .opt = .{ .idx = idx, .arg = rest } };
                if (p.i >= p.args.len) {
                    sys.eprint("{s}: option requires an argument -- '{c}'\n", .{ p.tool, c });
                    p.usageHint();
                    return error.Usage;
                }
                p.i += 1;
                return .{ .opt = .{ .idx = idx, .arg = p.args[p.i - 1] } };
            }
            sys.eprint("{s}: invalid option -- '{c}'\n", .{ p.tool, c });
            p.usageHint();
            return error.Usage;
        }
        while (true) {
            if (p.i >= p.args.len) return null;
            const a = p.args[p.i];
            p.i += 1;
            if (p.only_operands or a.len < 2 or a[0] != '-') return .{ .operand = a };
            if (std.mem.eql(u8, a, "--")) {
                p.only_operands = true;
                continue;
            }
            if (a[1] != '-') {
                p.cluster = a[1..];
                return p.next();
            }
            return p.long(a);
        }
    }

    fn long(p: *Parser, a: Arg) error{Usage}!?Event {
        const body = a[2..];
        const eq = std.mem.indexOfScalar(u8, body, '=');
        const name = if (eq) |e| body[0..e] else body;
        var found: ?usize = null;
        var ambiguous = false;
        for (p.specs, 0..) |s, idx| {
            if (s.long.len == 0 or !std.mem.startsWith(u8, s.long, name)) continue;
            if (s.long.len == name.len) { // an exact match wins over prefixes
                found = idx;
                ambiguous = false;
                break;
            }
            if (found != null) ambiguous = true else found = idx;
        }
        if (ambiguous) {
            sys.eprint("{s}: option '{s}' is ambiguous\n", .{ p.tool, a });
            p.usageHint();
            return error.Usage;
        }
        const idx = found orelse {
            sys.eprint("{s}: unrecognized option '{s}'\n", .{ p.tool, a });
            p.usageHint();
            return error.Usage;
        };
        const s = p.specs[idx];
        if (!s.arg) {
            if (eq != null) {
                sys.eprint("{s}: option '--{s}' doesn't allow an argument\n", .{ p.tool, s.long });
                p.usageHint();
                return error.Usage;
            }
            return .{ .opt = .{ .idx = idx, .arg = "" } };
        }
        if (eq) |e| return .{ .opt = .{ .idx = idx, .arg = body[e + 1 ..] } };
        if (p.i >= p.args.len) {
            sys.eprint("{s}: option '--{s}' requires an argument\n", .{ p.tool, s.long });
            p.usageHint();
            return error.Usage;
        }
        p.i += 1;
        return .{ .opt = .{ .idx = idx, .arg = p.args[p.i - 1] } };
    }
};

/// A decimal count as the coreutils read it: digits only, no sign (the caller handles a leading '-' or '+').
pub fn parseCount(s: []const u8) ?u64 {
    if (s.len == 0) return null;
    var v: u64 = 0;
    for (s) |c| {
        if (c < '0' or c > '9') return null;
        v = std.math.mul(u64, v, 10) catch return std.math.maxInt(u64);
        v = std.math.add(u64, v, c - '0') catch return std.math.maxInt(u64);
    }
    return v;
}

test "short options, clusters, attached and detached arguments" {
    const specs = [_]Spec{ .{ .short = 'n', .arg = true }, .{ .short = 'q' }, .{ .short = 'v', .long = "verbose" } };
    const args = [_]Arg{ "-qn5", "file", "-v", "-n", "7", "--", "-q" };
    var p: Parser = .{ .tool = "t", .specs = &specs, .args = &args };
    const e1 = (try p.next()).?;
    try std.testing.expectEqual(@as(usize, 1), e1.opt.idx); // q
    const e2 = (try p.next()).?;
    try std.testing.expectEqualStrings("5", e2.opt.arg); // n with the rest of the cluster
    try std.testing.expectEqualStrings("file", (try p.next()).?.operand);
    try std.testing.expectEqual(@as(usize, 2), (try p.next()).?.opt.idx); // v, after an operand: permutation
    try std.testing.expectEqualStrings("7", (try p.next()).?.opt.arg); // n with the next word
    try std.testing.expectEqualStrings("-q", (try p.next()).?.operand); // after `--` an operand
    try std.testing.expect((try p.next()) == null);
}

test "long options: exact, prefix, =value" {
    const specs = [_]Spec{ .{ .long = "lines", .arg = true }, .{ .long = "lang" } };
    const args = [_]Arg{ "--lines=3", "--lin", "4", "--lang" };
    var p: Parser = .{ .tool = "t", .specs = &specs, .args = &args };
    try std.testing.expectEqualStrings("3", (try p.next()).?.opt.arg);
    try std.testing.expectEqualStrings("4", (try p.next()).?.opt.arg);
    try std.testing.expectEqual(@as(usize, 1), (try p.next()).?.opt.idx);
}

test "counts" {
    try std.testing.expectEqual(@as(?u64, 42), parseCount("42"));
    try std.testing.expectEqual(@as(?u64, null), parseCount("4x"));
    try std.testing.expectEqual(@as(?u64, null), parseCount(""));
}
