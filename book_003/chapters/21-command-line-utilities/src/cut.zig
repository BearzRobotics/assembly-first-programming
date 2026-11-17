//! cut -b|-c|-f LIST [-d DELIM] [-s] [--complement] [--output-delimiter=STR] [FILE...]
//! Select bytes (-b, and -c, which equals -b in the C locale), or delimiter-separated fields (-f), by position.
//! LIST is `N`, `N-M`, `N-` or `-M`, comma separated; positions count from 1. Selected positions always come out in the
//! order of the input, once each, whatever the order of the list (`-f3,1` prints field 1 then field 3).
const std = @import("std");
const zu = @import("zu.zig");
const cli = zu.cli;
const io = zu.io;
const sys = zu.sys;

const specs = [_]cli.Spec{
    .{ .short = 'b', .long = "bytes", .arg = true },
    .{ .short = 'c', .long = "characters", .arg = true },
    .{ .short = 'f', .long = "fields", .arg = true },
    .{ .short = 'd', .long = "delimiter", .arg = true },
    .{ .short = 's', .long = "only-delimited" },
    .{ .long = "complement" },
    .{ .long = "output-delimiter", .arg = true },
    .{ .short = 'n' },
    .{ .long = "help" },
};

const Range = struct { lo: u64, hi: u64 }; // inclusive, 1-based; hi = maxInt means "to the end"

const List = struct {
    ranges: []Range,
    complement: bool,

    fn selected(l: *const List, pos: u64) bool {
        var hit = false;
        for (l.ranges) |r| {
            if (pos >= r.lo and pos <= r.hi) {
                hit = true;
                break;
            }
        }
        return hit != l.complement;
    }
};

pub const ListError = error{ Invalid, Decreasing, Zero, NoEndpoint, OutOfMemory };

/// Parse `1,3-5,8-`, merge overlaps, sort.
/// On error, `bad` is set to the text GNU cut quotes in its message.
pub fn parseList(arena: std.mem.Allocator, s: []const u8, bad: *[]const u8) ListError![]Range {
    var out: std.ArrayList(Range) = .empty;
    var it = std.mem.tokenizeAny(u8, s, ", ");
    var any = false;
    while (it.next()) |part| {
        any = true;
        const dash = std.mem.indexOfScalar(u8, part, '-');
        var lo: u64 = 1;
        var hi: u64 = std.math.maxInt(u64);
        if (dash) |d| {
            const a = part[0..d];
            const b = part[d + 1 ..];
            if (a.len == 0 and b.len == 0) return error.NoEndpoint;
            if (a.len > 0) lo = cli.parseCount(a) orelse {
                bad.* = part;
                return error.Invalid;
            };
            if (b.len > 0) hi = cli.parseCount(b) orelse {
                bad.* = b;
                return error.Invalid;
            };
            if (a.len > 0 and b.len > 0 and lo > hi) return error.Decreasing;
            if ((a.len > 0 and lo == 0) or (b.len > 0 and hi == 0)) return error.Zero;
        } else {
            lo = cli.parseCount(part) orelse {
                bad.* = part;
                return error.Invalid;
            };
            if (lo == 0) return error.Zero;
            hi = lo;
        }
        try out.append(arena, .{ .lo = lo, .hi = hi });
    }
    if (!any) return error.Zero;
    std.mem.sort(Range, out.items, {}, struct {
        fn lt(_: void, a: Range, b: Range) bool {
            return a.lo < b.lo;
        }
    }.lt);
    var merged: std.ArrayList(Range) = .empty;
    for (out.items) |r| {
        if (merged.items.len > 0 and r.lo <= merged.items[merged.items.len - 1].hi +| 1) {
            const last = &merged.items[merged.items.len - 1];
            last.hi = @max(last.hi, r.hi);
        } else try merged.append(arena, r);
    }
    return merged.items;
}

pub fn run(ctx: *zu.Ctx) u8 {
    var mode: u8 = 0; // 'b' (bytes and characters) or 'f'
    var list_text: []const u8 = "";
    var delim: u8 = '\t';
    var delim_set = false;
    var only_delimited = false;
    var complement = false;
    var out_delim: ?[]const u8 = null;
    var files: std.ArrayList(cli.Arg) = .empty;
    var p: cli.Parser = .{ .tool = ctx.tool, .specs = &specs, .args = ctx.args };
    while (p.next() catch return 1) |ev| switch (ev) {
        .operand => |a| files.append(ctx.arena, a) catch return 1,
        .opt => |o| switch (o.idx) {
            0, 1, 2 => {
                const m: u8 = if (o.idx == 2) 'f' else 'b';
                if (mode != 0 and mode != m) {
                    sys.eprint("cut: only one list may be specified\nTry 'cut --help' for more information.\n", .{});
                    return 1;
                }
                mode = m;
                list_text = o.arg;
            },
            3 => {
                if (o.arg.len != 1) {
                    sys.eprint("cut: the delimiter must be a single character\nTry 'cut --help' for more information.\n", .{});
                    return 1;
                }
                delim = o.arg[0];
                delim_set = true;
            },
            4 => only_delimited = true,
            5 => complement = true,
            6 => out_delim = o.arg,
            7 => {},
            else => {
                ctx.out.write("usage: cut -b|-c|-f LIST [-d DELIM] [-s] [--complement] [FILE]...\n");
                return 0;
            },
        },
    };
    if (mode == 0) {
        sys.eprint("cut: you must specify a list of bytes, characters, or fields\nTry 'cut --help' for more information.\n", .{});
        return 1;
    }
    if (mode == 'b' and (delim_set or only_delimited)) {
        sys.eprint("cut: an input delimiter may be specified only when operating on fields\nTry 'cut --help' for more information.\n", .{});
        return 1;
    }
    var bad: []const u8 = "";
    const ranges = parseList(ctx.arena, list_text, &bad) catch |e| {
        switch (e) {
            error.Zero => sys.eprint("cut: {s} are numbered from 1\nTry 'cut --help' for more information.\n", .{if (mode == 'f') "fields" else "byte/character positions"}),
            error.Decreasing => sys.eprint("cut: invalid decreasing range\nTry 'cut --help' for more information.\n", .{}),
            error.NoEndpoint => sys.eprint("cut: invalid range with no endpoint: {s}\nTry 'cut --help' for more information.\n", .{list_text}),
            else => sys.eprint("cut: invalid {s} '{s}'\nTry 'cut --help' for more information.\n", .{ if (mode == 'f') "field value" else "byte/character position", bad }),
        }
        return 1;
    };
    const list: List = .{ .ranges = ranges, .complement = complement };
    if (files.items.len == 0) files.append(ctx.arena, "-") catch return 1;

    const dstr: [1]u8 = .{delim};
    const odelim: []const u8 = out_delim orelse &dstr;
    var status: u8 = 0;
    var line: std.ArrayList(u8) = .empty;
    var has_nl = false;
    for (files.items) |name| {
        var in = io.openOperand(ctx.tool, name) orelse {
            status = 1;
            continue;
        };
        defer io.closeInput(in);
        while (true) {
            const got = in.readLine(ctx.gpa, &line, &has_nl) catch {
                io.readError(ctx.tool, name);
                status = 1;
                break;
            };
            if (!got) break;
            if (mode == 'b') cutBytes(ctx.out, line.items, &list) else cutFields(ctx.out, line.items, &list, delim, only_delimited, odelim);
        }
    }
    return status;
}

fn cutBytes(out: *io.Out, line: []const u8, list: *const List) void {
    for (line, 1..) |c, pos| if (list.selected(pos)) out.byte(c);
    out.byte('\n');
}

fn cutFields(out: *io.Out, line: []const u8, list: *const List, delim: u8, only_delimited: bool, odelim: []const u8) void {
    if (std.mem.indexOfScalar(u8, line, delim) == null) {
        if (!only_delimited) {
            out.write(line);
            out.byte('\n');
        }
        return;
    }
    var it = std.mem.splitScalar(u8, line, delim);
    var pos: u64 = 0;
    var printed: u64 = 0;
    var pending: ?[]const u8 = null; // the bug variant holds the last selected field back and drops it
    const bug = zu.config.bug.len > 0 and std.mem.eql(u8, zu.config.bug, "cut_skip_last");
    while (it.next()) |f| {
        pos += 1;
        if (!list.selected(pos)) continue;
        if (bug) {
            if (pending) |q| {
                if (printed > 0) out.write(odelim);
                out.write(q);
                printed += 1;
            }
            pending = f;
            continue;
        }
        if (printed > 0) out.write(odelim);
        out.write(f);
        printed += 1;
    }
    if (bug and printed < 2) if (pending) |q| {
        if (printed > 0) out.write(odelim);
        out.write(q);
    };
    out.byte('\n');
}

test "list parsing merges and sorts" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var bad: []const u8 = "";
    const r = try parseList(arena.allocator(), "5-7,1,3-4,6-", &bad);
    try std.testing.expectEqual(@as(usize, 2), r.len); // 1 and 3-end
    try std.testing.expectEqual(@as(u64, 3), r[1].lo);
    try std.testing.expectError(error.Zero, parseList(arena.allocator(), "0", &bad));
    try std.testing.expectError(error.Decreasing, parseList(arena.allocator(), "5-2", &bad));
    try std.testing.expectError(error.Invalid, parseList(arena.allocator(), "a", &bad));
}
