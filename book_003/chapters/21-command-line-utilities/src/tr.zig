//! tr [-c] [-d] [-s] [-t] SET1 [SET2]: translate, delete or squeeze bytes read from standard input.
//! A SET is a string in which `a-z` is a range, `[:upper:]` a character class, and `\n \t \\ \NNN` escapes. tr reads
//! standard input only (it has no file operands: a long-standing Unix design choice).
const std = @import("std");
const zu = @import("zu.zig");
const cli = zu.cli;
const io = zu.io;
const sys = zu.sys;

const specs = [_]cli.Spec{
    .{ .short = 'c', .long = "complement" },
    .{ .short = 'C' },
    .{ .short = 'd', .long = "delete" },
    .{ .short = 's', .long = "squeeze-repeats" },
    .{ .short = 't', .long = "truncate-set1" },
    .{ .long = "help" },
};

const SetError = error{ BadRange, BadClass, OutOfMemory };
var bad_class: []const u8 = "";

fn classFn(name: []const u8) ?*const fn (u8) bool {
    const T = struct {
        fn alpha(c: u8) bool { return std.ascii.isAlphabetic(c); }
        fn alnum(c: u8) bool { return std.ascii.isAlphanumeric(c); }
        fn blank(c: u8) bool { return c == ' ' or c == '\t'; }
        fn cntrl(c: u8) bool { return std.ascii.isControl(c); }
        fn digit(c: u8) bool { return std.ascii.isDigit(c); }
        fn graph(c: u8) bool { return c > 0x20 and c < 0x7f; }
        fn lower(c: u8) bool { return std.ascii.isLower(c); }
        fn print(c: u8) bool { return c >= 0x20 and c < 0x7f; }
        fn punct(c: u8) bool { return c > 0x20 and c < 0x7f and !std.ascii.isAlphanumeric(c); }
        fn space(c: u8) bool { return std.ascii.isWhitespace(c); }
        fn upper(c: u8) bool { return std.ascii.isUpper(c); }
        fn xdigit(c: u8) bool { return std.ascii.isHex(c); }
    };
    const table = .{
        .{ "alpha", T.alpha }, .{ "alnum", T.alnum }, .{ "blank", T.blank }, .{ "cntrl", T.cntrl },
        .{ "digit", T.digit }, .{ "graph", T.graph }, .{ "lower", T.lower }, .{ "print", T.print },
        .{ "punct", T.punct }, .{ "space", T.space }, .{ "upper", T.upper }, .{ "xdigit", T.xdigit },
    };
    inline for (table) |e| if (std.mem.eql(u8, name, e[0])) return e[1];
    return null;
}

/// One character of a set string, after escapes: the byte and how many source bytes it used.
fn unescape(s: []const u8, i: usize) struct { c: u8, n: usize } {
    if (s[i] != '\\' or i + 1 >= s.len) return .{ .c = s[i], .n = 1 };
    const e = s[i + 1];
    switch (e) {
        'a' => return .{ .c = 7, .n = 2 },
        'b' => return .{ .c = 8, .n = 2 },
        'f' => return .{ .c = 12, .n = 2 },
        'n' => return .{ .c = 10, .n = 2 },
        'r' => return .{ .c = 13, .n = 2 },
        't' => return .{ .c = 9, .n = 2 },
        'v' => return .{ .c = 11, .n = 2 },
        '0'...'7' => {
            var v: u32 = 0;
            var n: usize = 1;
            while (n < 4 and i + n < s.len and s[i + n] >= '0' and s[i + n] <= '7') : (n += 1) v = v * 8 + (s[i + n] - '0');
            return .{ .c = @truncate(v), .n = n };
        },
        else => return .{ .c = e, .n = 2 }, // `\\` and `\x` for any other x: the character itself
    }
}

/// Expand a set string into the list of bytes it names, in order.
pub fn expand(arena: std.mem.Allocator, s: []const u8) SetError![]u8 {
    var out: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    while (i < s.len) {
        if (s[i] == '[' and i + 1 < s.len and s[i + 1] == ':') {
            if (std.mem.indexOfPos(u8, s, i + 2, ":]")) |end| {
                const f = classFn(s[i + 2 .. end]) orelse {
                    bad_class = s[i + 2 .. end];
                    return error.BadClass;
                };
                var c: usize = 0;
                while (c < 256) : (c += 1) if (f(@intCast(c))) try out.append(arena, @intCast(c));
                i = end + 2;
                continue;
            }
        }
        const a = unescape(s, i);
        i += a.n;
        if (i + 1 < s.len and s[i] == '-') {
            const b = unescape(s, i + 1);
            if (b.c < a.c) return error.BadRange;
            var c: usize = a.c;
            while (c <= b.c) : (c += 1) try out.append(arena, @intCast(c));
            i += 1 + b.n;
        } else try out.append(arena, a.c);
    }
    return out.items;
}

pub fn run(ctx: *zu.Ctx) u8 {
    var complement = false;
    var delete = false;
    var squeeze = false;
    var truncate = false;
    var sets: std.ArrayList(cli.Arg) = .empty;
    var p: cli.Parser = .{ .tool = ctx.tool, .specs = &specs, .args = ctx.args };
    while (p.next() catch return 1) |ev| switch (ev) {
        .operand => |a| sets.append(ctx.arena, a) catch return 1,
        .opt => |o| switch (o.idx) {
            0, 1 => complement = true,
            2 => delete = true,
            3 => squeeze = true,
            4 => truncate = true,
            else => {
                ctx.out.write("usage: tr [-cdst] SET1 [SET2]\nTranslate, squeeze, and/or delete characters from standard input.\n");
                return 0;
            },
        },
    };
    const hint = "Try 'tr --help' for more information.\n";
    if (sets.items.len == 0) {
        sys.eprint("tr: missing operand\n{s}", .{hint});
        return 1;
    }
    const want_two = !delete and !squeeze;
    if (want_two and sets.items.len == 1) {
        sys.eprint("tr: missing operand after '{s}'\nTwo strings must be given when translating.\n{s}", .{ sets.items[0], hint });
        return 1;
    }
    if (sets.items.len > 2 or (delete and !squeeze and sets.items.len > 1)) {
        const extra = if (sets.items.len > 2) sets.items[2] else sets.items[1];
        if (delete and !squeeze and sets.items.len == 2) {
            sys.eprint("tr: extra operand '{s}'\nOnly one string may be given when deleting without squeezing repeats.\n{s}", .{ extra, hint });
        } else sys.eprint("tr: extra operand '{s}'\n{s}", .{ extra, hint });
        return 1;
    }
    const set1raw = expand(ctx.arena, sets.items[0]) catch |e| return setError(e, sets.items[0]);
    var set2: []u8 = &.{};
    if (sets.items.len == 2) set2 = expand(ctx.arena, sets.items[1]) catch |e| return setError(e, sets.items[1]);

    // SET1 as a list; with -c it is every byte not named, in ascending order
    var set1: []u8 = set1raw;
    if (complement) {
        var named: [256]bool = @splat(false);
        for (set1raw) |c| named[c] = true;
        var list: std.ArrayList(u8) = .empty;
        for (0..256) |c| if (!named[c]) list.append(ctx.arena, @intCast(c)) catch return 1;
        set1 = list.items;
    }

    var map: [256]u8 = undefined;
    for (0..256) |c| map[c] = @intCast(c);
    var del: [256]bool = @splat(false);
    var sq: [256]bool = @splat(false);
    const translating = sets.items.len == 2 and !delete;
    if (delete) {
        for (set1) |c| del[c] = true;
    } else if (translating) {
        if (set2.len == 0 and set1.len > 0) {
            sys.eprint("tr: when not truncating set1, string2 must be non-empty\n", .{});
            return 1;
        }
        const n = if (truncate) @min(set1.len, set2.len) else set1.len;
        for (set1[0..n], 0..) |c, i| map[c] = if (i < set2.len) set2[i] else set2[set2.len - 1];
    }
    if (squeeze) {
        const target = if (sets.items.len == 2) set2 else set1;
        for (target) |c| sq[c] = true;
    }

    var in: io.Input = .{ .fd = 0, .buf = &io.shared_buf };
    var last: i32 = -1; // the last byte written, for -s
    while (true) {
        const more = in.fill() catch {
            sys.eprint("tr: read error: {s}\n", .{sys.strerror(sys.last)});
            return 1;
        };
        if (!more) break;
        for (in.chunk()) |c0| {
            if (del[c0]) continue;
            const c = map[c0];
            if (squeeze and sq[c] and last == c) continue;
            ctx.out.byte(c);
            last = c;
        }
        in.consume(in.chunk().len);
    }
    return 0;
}

fn setError(e: SetError, which: []const u8) u8 {
    switch (e) {
        error.BadRange => {
            // GNU names the offending range; find it for the message
            var i: usize = 0;
            while (i + 2 < which.len) : (i += 1) {
                if (which[i + 1] == '-' and which[i + 2] < which[i]) {
                    sys.eprint("tr: range-endpoints of '{c}-{c}' are in reverse collating sequence order\n", .{ which[i], which[i + 2] });
                    return 1;
                }
            }
            sys.eprint("tr: range-endpoints are in reverse collating sequence order\n", .{});
        },
        error.BadClass => sys.eprint("tr: invalid character class '{s}'\n", .{bad_class}),
        error.OutOfMemory => sys.eprint("tr: out of memory\n", .{}),
    }
    return 1;
}

test "expand: ranges, classes, escapes" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectEqualStrings("abcx", try expand(a, "a-cx"));
    try std.testing.expectEqualStrings("a\n\t", try expand(a, "a\\n\\t"));
    try std.testing.expectEqualStrings("A", try expand(a, "\\101"));
    try std.testing.expectEqual(@as(usize, 26), (try expand(a, "[:upper:]")).len);
    try std.testing.expectError(error.BadRange, expand(a, "z-a"));
    try std.testing.expectEqualStrings("a-", try expand(a, "a\\-")); // an escaped dash is a dash
}
