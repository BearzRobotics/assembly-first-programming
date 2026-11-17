//! grep [-ivncqlLFxHhs] [-e PATTERN]... [PATTERN] [FILE...]: print the lines that match a pattern.
//! The pattern language is a small subset of POSIX basic regular expressions: `.` any byte, `[abc]` `[^abc]` `[a-z]`
//! `[[:digit:]]` sets, `x*` zero or more of the one-item atom before, `^` and `$` anchors, `\c` for a literal c. Not
//! implemented (the chapter says so): `\(..\)` groups, back-references, `\{n,m\}`, `\+ \? \|`, -E, -w, -o, -r, and GNU grep's
//! "Binary file matches" rule. Matching is a backtracking walk over the items: simple, and exponential only for patterns
//! that nest repetition, which this subset cannot express.
const std = @import("std");
const zu = @import("zu.zig");
const cli = zu.cli;
const io = zu.io;
const sys = zu.sys;

const specs = [_]cli.Spec{
    .{ .short = 'e', .long = "regexp", .arg = true },
    .{ .short = 'i', .long = "ignore-case" },
    .{ .short = 'v', .long = "invert-match" },
    .{ .short = 'n', .long = "line-number" },
    .{ .short = 'c', .long = "count" },
    .{ .short = 'q', .long = "quiet" },
    .{ .long = "silent" },
    .{ .short = 'l', .long = "files-with-matches" },
    .{ .short = 'L', .long = "files-without-match" },
    .{ .short = 'F', .long = "fixed-strings" },
    .{ .short = 'x', .long = "line-regexp" },
    .{ .short = 'H', .long = "with-filename" },
    .{ .short = 'h', .long = "no-filename" },
    .{ .short = 's', .long = "no-messages" },
    .{ .long = "help" },
};

const Kind = enum { ch, any, set };

const Item = struct {
    kind: Kind,
    c: u8 = 0,
    set: [256]bool = @splat(false),
    star: bool = false,

    fn matches(it: *const Item, b: u8) bool {
        return switch (it.kind) {
            .ch => it.c == b,
            .any => true,
            .set => it.set[b],
        };
    }
};

pub const Pattern = struct {
    items: []Item,
    bol: bool,
    eol: bool,
};

pub const CompileError = error{ UnmatchedBracket, TrailingBackslash, BadClass, OutOfMemory };

fn classPred(name: []const u8) ?*const fn (u8) bool {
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

pub fn compile(arena: std.mem.Allocator, pat: []const u8, fold: bool) CompileError!Pattern {
    var items: std.ArrayList(Item) = .empty;
    var i: usize = 0;
    var bol = false;
    var eol = false;
    if (pat.len > 0 and pat[0] == '^') {
        bol = true;
        i = 1;
    }
    while (i < pat.len) {
        const c = pat[i];
        if (c == '$' and i == pat.len - 1) {
            eol = true;
            i += 1;
            continue;
        }
        if (c == '*' and items.items.len > 0) {
            items.items[items.items.len - 1].star = true;
            i += 1;
            continue;
        }
        if (c == '.') {
            try items.append(arena, .{ .kind = .any });
            i += 1;
        } else if (c == '[') {
            var it: Item = .{ .kind = .set };
            var j = i + 1;
            var neg = false;
            if (j < pat.len and pat[j] == '^') {
                neg = true;
                j += 1;
            }
            var first = true;
            while (true) {
                if (j >= pat.len) return error.UnmatchedBracket;
                const d = pat[j];
                if (d == ']' and !first) break;
                first = false;
                if (d == '[' and j + 1 < pat.len and pat[j + 1] == ':') {
                    const end = std.mem.indexOfPos(u8, pat, j + 2, ":]") orelse return error.UnmatchedBracket;
                    const f = classPred(pat[j + 2 .. end]) orelse return error.BadClass;
                    for (0..256) |b| if (f(@intCast(b))) {
                        it.set[b] = true;
                    };
                    j = end + 2;
                    continue;
                }
                if (j + 2 < pat.len and pat[j + 1] == '-' and pat[j + 2] != ']') {
                    var b: usize = d;
                    while (b <= pat[j + 2]) : (b += 1) it.set[b] = true;
                    j += 3;
                    continue;
                }
                it.set[d] = true;
                j += 1;
            }
            if (fold) for (0..256) |b| if (it.set[b]) {
                it.set[std.ascii.toLower(@intCast(b))] = true;
                it.set[std.ascii.toUpper(@intCast(b))] = true;
            };
            if (neg) for (0..256) |b| {
                it.set[b] = !it.set[b];
            };
            try items.append(arena, it);
            i = j + 1;
        } else if (c == '\\') {
            if (i + 1 >= pat.len) return error.TrailingBackslash;
            try items.append(arena, .{ .kind = .ch, .c = if (fold) std.ascii.toLower(pat[i + 1]) else pat[i + 1] });
            i += 2;
        } else {
            try items.append(arena, .{ .kind = .ch, .c = if (fold) std.ascii.toLower(c) else c });
            i += 1;
        }
    }
    return .{ .items = items.items, .bol = bol, .eol = eol };
}

fn matchHere(items: []const Item, eol: bool, line: []const u8, pos: usize) bool {
    if (items.len == 0) return !eol or pos == line.len;
    const it = &items[0];
    if (it.star) {
        var n: usize = 0;
        while (pos + n < line.len and it.matches(line[pos + n])) n += 1;
        while (true) {
            if (matchHere(items[1..], eol, line, pos + n)) return true;
            if (n == 0) return false;
            n -= 1;
        }
    }
    if (pos < line.len and it.matches(line[pos])) return matchHere(items[1..], eol, line, pos + 1);
    return false;
}

/// Does the pattern match somewhere in `line` (`line` already lower-cased when the match ignores case)?
pub fn search(p: Pattern, line: []const u8) bool {
    if (p.bol) return matchHere(p.items, p.eol, line, 0);
    var start: usize = 0;
    while (start <= line.len) : (start += 1) if (matchHere(p.items, p.eol, line, start)) return true;
    return false;
}

const Matcher = struct {
    regex: []Pattern,
    fixed: []const []const u8,
    use_fixed: bool,
    whole: bool,
    fold: bool,
    scratch: std.ArrayList(u8) = .empty,

    fn test_(m: *Matcher, gpa: std.mem.Allocator, line: []const u8) bool {
        var text = line;
        if (m.fold) {
            m.scratch.clearRetainingCapacity();
            m.scratch.appendSlice(gpa, line) catch return false;
            for (m.scratch.items) |*c| c.* = std.ascii.toLower(c.*);
            text = m.scratch.items;
        }
        if (m.use_fixed) {
            for (m.fixed) |f| {
                if (m.whole) {
                    if (std.mem.eql(u8, text, f)) return true;
                } else if (std.mem.indexOf(u8, text, f) != null) return true;
            }
            return false;
        }
        for (m.regex) |p| {
            var q = p;
            if (m.whole) {
                q.bol = true;
                q.eol = true;
            }
            if (search(q, text)) return true;
        }
        return false;
    }
};

pub fn run(ctx: *zu.Ctx) u8 {
    var patterns: std.ArrayList([]const u8) = .empty;
    var fold = false;
    var invert = false;
    var number = false;
    var count = false;
    var quiet = false;
    var list = false;
    var list_not = false;
    var fixed = false;
    var whole = false;
    var with_name: ?bool = null;
    var no_msgs = false;
    var operands: std.ArrayList(cli.Arg) = .empty;
    var p: cli.Parser = .{ .tool = ctx.tool, .specs = &specs, .args = ctx.args };
    while (p.next() catch return 2) |ev| switch (ev) {
        .operand => |a| operands.append(ctx.arena, a) catch return 2,
        .opt => |o| switch (o.idx) {
            0 => patterns.append(ctx.arena, o.arg) catch return 2,
            1 => fold = true,
            2 => invert = true,
            3 => number = true,
            4 => count = true,
            5, 6 => quiet = true,
            7 => list = true,
            8 => list_not = true,
            9 => fixed = true,
            10 => whole = true,
            11 => with_name = true,
            12 => with_name = false,
            13 => no_msgs = true,
            else => {
                ctx.out.write("usage: grep [OPTION]... PATTERNS [FILE]...\n");
                return 0;
            },
        },
    };
    io.quiet_open = no_msgs;
    var first_file: usize = 0;
    if (patterns.items.len == 0) {
        if (operands.items.len == 0) {
            sys.eprint("Usage: grep [OPTION]... PATTERNS [FILE]...\nTry 'grep --help' for more information.\n", .{});
            return 2;
        }
        patterns.append(ctx.arena, operands.items[0]) catch return 2;
        first_file = 1;
    }
    const files = operands.items[first_file..];

    // a pattern string may hold several patterns, one per line
    var one: std.ArrayList([]const u8) = .empty;
    for (patterns.items) |ps| {
        var it = std.mem.splitScalar(u8, ps, '\n');
        while (it.next()) |q| {
            if (fold and fixed) {
                const lowered = ctx.arena.dupe(u8, q) catch return 2;
                for (lowered) |*c| c.* = std.ascii.toLower(c.*);
                one.append(ctx.arena, lowered) catch return 2;
            } else one.append(ctx.arena, q) catch return 2;
        }
    }
    var regex: std.ArrayList(Pattern) = .empty;
    if (!fixed) for (one.items) |q| {
        const c = compile(ctx.arena, q, fold) catch |e| {
            switch (e) {
                error.UnmatchedBracket => sys.eprint("grep: Unmatched [, [^, [:, [., or [=\n", .{}),
                error.TrailingBackslash => sys.eprint("grep: Trailing backslash\n", .{}),
                error.BadClass => sys.eprint("grep: Invalid character class name\n", .{}),
                error.OutOfMemory => sys.eprint("grep: out of memory\n", .{}),
            }
            return 2;
        };
        regex.append(ctx.arena, c) catch return 2;
    };
    var m: Matcher = .{ .regex = regex.items, .fixed = one.items, .use_fixed = fixed, .whole = whole, .fold = fold };

    const names = with_name orelse (files.len > 1);
    var err = false;
    var any_match = false;
    const stdin_only = [_]cli.Arg{"-"};
    const targets: []const cli.Arg = if (files.len == 0) &stdin_only else files;
    for (targets) |name| {
        var in = io.openOperand(ctx.tool, name) orelse blk: {
            // io.openOperand already printed the message: -s hides it, so reopen quietly to learn the failure only
            break :blk null;
        } orelse {
            err = true;
            continue;
        };
        defer io.closeInput(in);
        const shown: []const u8 = if (std.mem.eql(u8, name, "-")) "(standard input)" else name;
        var line: std.ArrayList(u8) = .empty;
        var nl = false;
        var no: u64 = 0;
        var matched: u64 = 0;
        while (true) {
            const got = in.readLine(ctx.gpa, &line, &nl) catch {
                if (!no_msgs) io.readError(ctx.tool, name);
                err = true;
                break;
            };
            if (!got) break;
            no += 1;
            const hit = m.test_(ctx.gpa, line.items) != invert;
            if (!hit) continue;
            matched += 1;
            any_match = true;
            if (quiet) {
                ctx.out.flush();
                return 0;
            }
            if (list or list_not) break;
            if (count) continue;
            if (names) ctx.out.print("{s}:", .{shown});
            if (number) ctx.out.print("{d}:", .{no});
            ctx.out.write(line.items);
            ctx.out.byte('\n');
        }
        if (count and !list and !list_not) {
            if (names) ctx.out.print("{s}:", .{shown});
            ctx.out.print("{d}\n", .{matched});
        }
        if ((list and matched > 0) or (list_not and matched == 0)) ctx.out.print("{s}\n", .{shown});
    }
    if (err and !(quiet and any_match)) return 2;
    return if (any_match) 0 else 1;
}

test "patterns" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expect(search(try compile(a, "b.d", false), "abcde"));
    try std.testing.expect(!search(try compile(a, "^b", false), "abc"));
    try std.testing.expect(search(try compile(a, "c$", false), "abc"));
    try std.testing.expect(search(try compile(a, "a*b", false), "xaaab"));
    try std.testing.expect(search(try compile(a, "[[:digit:]][a-c]", false), "x7b"));
    try std.testing.expect(!search(try compile(a, "[^a-c]", false), "abc"));
    try std.testing.expect(search(try compile(a, "*a", false), "*a")); // a leading * is literal
    try std.testing.expect(search(try compile(a, "a\\.b", false), "a.b"));
    try std.testing.expect(!search(try compile(a, "a\\.b", false), "axb"));
    try std.testing.expectError(error.UnmatchedBracket, compile(a, "[a", false));
}
