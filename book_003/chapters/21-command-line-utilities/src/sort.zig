//! sort [-nrufbsc] [-k KEY]... [-t SEP] [-o FILE] [FILE...]: sort lines. Reads every input line into memory (a sort must).
//! Comparison is by bytes (the C locale; LC_COLLATE is ignored on purpose: see the chapter). A key is `F[.C][,F[.C]][nrfb]`.
//! The sort is stable in effect: when all keys compare equal, the whole line decides ("last-resort comparison"), unless -s.
const std = @import("std");
const zu = @import("zu.zig");
const cli = zu.cli;
const io = zu.io;
const sys = zu.sys;

const specs = [_]cli.Spec{
    .{ .short = 'n', .long = "numeric-sort" },
    .{ .short = 'r', .long = "reverse" },
    .{ .short = 'u', .long = "unique" },
    .{ .short = 'f', .long = "ignore-case" },
    .{ .short = 'b', .long = "ignore-leading-blanks" },
    .{ .short = 's', .long = "stable" },
    .{ .short = 'c', .long = "check" },
    .{ .short = 'k', .long = "key", .arg = true },
    .{ .short = 't', .long = "field-separator", .arg = true },
    .{ .short = 'o', .long = "output", .arg = true },
    .{ .long = "help" },
};

const Opts = struct { n: bool = false, r: bool = false, f: bool = false, b: bool = false };

fn any(o: Opts) bool {
    return o.n or o.r or o.f or o.b;
}

const Key = struct {
    sf: u64, // start field, 1-based
    sc: u64, // start character within the field (1-based), 0: the field start
    ef: u64, // end field (0: through the end of the line)
    ec: u64, // end character within the end field (0: the whole field)
    o: Opts,
};

const Line = []const u8;

const Settings = struct {
    keys: []const Key,
    global: Opts,
    sep: ?u8,
    stable: bool,
    unique: bool,
};

fn isBlank(c: u8) bool {
    return c == ' ' or c == '\t';
}

/// Start of field `n` (1-based) of `line`.
fn fieldStart(line: Line, n: u64, sep: ?u8) usize {
    var pos: usize = 0;
    var k: u64 = 1;
    while (k < n) : (k += 1) {
        if (sep) |s| {
            while (pos < line.len and line[pos] != s) pos += 1;
            if (pos < line.len) pos += 1 else return line.len;
        } else {
            while (pos < line.len and isBlank(line[pos])) pos += 1;
            while (pos < line.len and !isBlank(line[pos])) pos += 1;
        }
    }
    return pos;
}

/// End of the field that starts at `start`.
fn fieldEnd(line: Line, start: usize, sep: ?u8) usize {
    var pos = start;
    if (sep) |s| {
        while (pos < line.len and line[pos] != s) pos += 1;
    } else {
        while (pos < line.len and isBlank(line[pos])) pos += 1;
        while (pos < line.len and !isBlank(line[pos])) pos += 1;
    }
    return pos;
}

fn keyText(line: Line, k: Key, sep: ?u8, o: Opts) Line {
    var b = fieldStart(line, k.sf, sep);
    if (o.b) while (b < line.len and isBlank(line[b])) : (b += 1) {};
    if (k.sc > 1) b = @min(line.len, b + @as(usize, @intCast(k.sc - 1)));
    var e: usize = line.len;
    if (k.ef != 0) {
        const fs = fieldStart(line, k.ef, sep);
        e = if (k.ec == 0) fieldEnd(line, fs, sep) else @min(line.len, fs + @as(usize, @intCast(k.ec)));
    }
    if (e < b) e = b;
    return line[b..e];
}

/// A number as `sort -n` reads it: leading blanks, an optional '-', digits, an optional '.' and digits. Anything else
/// ends the number; no digits at all means zero.
const Num = struct { neg: bool, int: []const u8, frac: []const u8 };

fn parseNum(s: Line) Num {
    var i: usize = 0;
    while (i < s.len and isBlank(s[i])) i += 1;
    var neg = false;
    if (i < s.len and s[i] == '-') {
        neg = true;
        i += 1;
    }
    const ib = i;
    while (i < s.len and std.ascii.isDigit(s[i])) i += 1;
    var int = s[ib..i];
    var frac: []const u8 = "";
    if (i < s.len and s[i] == '.') {
        const fb = i + 1;
        var j = fb;
        while (j < s.len and std.ascii.isDigit(s[j])) j += 1;
        frac = s[fb..j];
    }
    while (int.len > 0 and int[0] == '0') int = int[1..];
    while (frac.len > 0 and frac[frac.len - 1] == '0') frac = frac[0 .. frac.len - 1];
    if (int.len == 0 and frac.len == 0) neg = false; // -0 equals 0
    return .{ .neg = neg, .int = int, .frac = frac };
}

fn numOrder(a: Line, b: Line) std.math.Order {
    const x = parseNum(a);
    const y = parseNum(b);
    if (x.neg != y.neg) return if (x.neg) .lt else .gt;
    var o: std.math.Order = .eq;
    if (x.int.len != y.int.len) {
        o = std.math.order(x.int.len, y.int.len);
    } else {
        o = std.mem.order(u8, x.int, y.int);
        if (o == .eq) o = std.mem.order(u8, x.frac, y.frac);
    }
    return if (x.neg) o.invert() else o;
}

fn foldOrder(a: Line, b: Line) std.math.Order {
    var i: usize = 0;
    while (i < a.len and i < b.len) : (i += 1) {
        const x = std.ascii.toUpper(a[i]);
        const y = std.ascii.toUpper(b[i]);
        if (x != y) return std.math.order(x, y);
    }
    return std.math.order(a.len, b.len);
}

/// Compare by the keys only (no last-resort comparison).
fn keyOrder(s: *const Settings, a: Line, b: Line) std.math.Order {
    if (s.keys.len == 0) { // no -k: the whole line is the one key and the global options apply
        const ord = oneKey(a, b, s.global, true);
        return if (s.global.r) ord.invert() else ord;
    }
    for (s.keys) |k| {
        const o = if (any(k.o)) k.o else s.global; // a key with its own options ignores the global ones (GNU)
        const ord = oneKey(keyText(a, k, s.sep, o), keyText(b, k, s.sep, o), o, false);
        if (ord != .eq) return if (o.r) ord.invert() else ord;
    }
    return .eq;
}

fn oneKey(a: Line, b: Line, o: Opts, trim: bool) std.math.Order {
    var x = a;
    var y = b;
    if (o.b and trim) {
        x = std.mem.trimStart(u8, x, " \t");
        y = std.mem.trimStart(u8, y, " \t");
    }
    return if (o.n) numOrder(x, y) else if (o.f) foldOrder(x, y) else std.mem.order(u8, x, y);
}

fn lineOrder(s: *const Settings, a: Line, b: Line) std.math.Order {
    const k = keyOrder(s, a, b);
    if (k != .eq or s.stable or s.unique) return k;
    if (zu.config.bug.len > 0 and std.mem.eql(u8, zu.config.bug, "sort_unstable")) return .eq; // the bug: no last resort
    const o = std.mem.order(u8, a, b);
    return if (s.global.r) o.invert() else o;
}

fn parseKey(spec: []const u8) ?Key {
    var k: Key = .{ .sf = 0, .sc = 0, .ef = 0, .ec = 0, .o = .{} };
    var i: usize = 0;
    const num = struct {
        fn get(s: []const u8, pos: *usize) ?u64 {
            const b = pos.*;
            while (pos.* < s.len and std.ascii.isDigit(s[pos.*])) pos.* += 1;
            if (pos.* == b) return null;
            return cli.parseCount(s[b..pos.*]);
        }
    }.get;
    k.sf = num(spec, &i) orelse return null;
    if (i < spec.len and spec[i] == '.') {
        i += 1;
        k.sc = num(spec, &i) orelse return null;
    }
    while (i < spec.len and std.mem.indexOfScalar(u8, "nrfb", spec[i]) != null) : (i += 1) setOpt(&k.o, spec[i]);
    if (i < spec.len and spec[i] == ',') {
        i += 1;
        k.ef = num(spec, &i) orelse return null;
        if (i < spec.len and spec[i] == '.') {
            i += 1;
            k.ec = num(spec, &i) orelse return null;
        }
        while (i < spec.len and std.mem.indexOfScalar(u8, "nrfb", spec[i]) != null) : (i += 1) setOpt(&k.o, spec[i]);
    }
    if (i != spec.len) return null;
    return k;
}

fn setOpt(o: *Opts, c: u8) void {
    switch (c) {
        'n' => o.n = true,
        'r' => o.r = true,
        'f' => o.f = true,
        'b' => o.b = true,
        else => {},
    }
}

pub fn run(ctx: *zu.Ctx) u8 {
    var global: Opts = .{};
    var unique = false;
    var stable = false;
    var check = false;
    var sep: ?u8 = null;
    var out_file: ?cli.Arg = null;
    var keys: std.ArrayList(Key) = .empty;
    var files: std.ArrayList(cli.Arg) = .empty;
    var p: cli.Parser = .{ .tool = ctx.tool, .specs = &specs, .args = ctx.args };
    while (p.next() catch return 2) |ev| switch (ev) {
        .operand => |a| files.append(ctx.arena, a) catch return 2,
        .opt => |o| switch (o.idx) {
            0 => global.n = true,
            1 => global.r = true,
            2 => unique = true,
            3 => global.f = true,
            4 => global.b = true,
            5 => stable = true,
            6 => check = true,
            7 => {
                const k = parseKey(o.arg) orelse {
                    if (o.arg.len > 0 and o.arg[0] == '0') sys.eprint("sort: field number is zero: invalid field specification '{s}'\n", .{o.arg}) else if (o.arg.len == 0 or !std.ascii.isDigit(o.arg[0])) sys.eprint("sort: invalid number at field start: invalid count at start of '{s}'\n", .{o.arg}) else sys.eprint("sort: stray character in field spec: invalid field specification '{s}'\n", .{o.arg});
                    return 2;
                };
                if (k.sf == 0) {
                    sys.eprint("sort: field number is zero: invalid field specification '{s}'\n", .{o.arg});
                    return 2;
                }
                keys.append(ctx.arena, k) catch return 2;
            },
            8 => {
                if (o.arg.len != 1) {
                    sys.eprint("sort: multi-character tab '{s}'\n", .{o.arg});
                    return 2;
                }
                sep = o.arg[0];
            },
            9 => out_file = ctx.arena.dupeSentinel(u8, o.arg, 0) catch return 2,
            else => {
                ctx.out.write("usage: sort [-nrufbsc] [-k KEY]... [-t SEP] [-o FILE] [FILE]...\n");
                return 0;
            },
        },
    };
    const settings: Settings = .{ .keys = keys.items, .global = global, .sep = sep, .stable = stable, .unique = unique };
    if (files.items.len == 0) files.append(ctx.arena, "-") catch return 2;

    if (check) return checkOrder(ctx, &settings, files.items[0]);

    // read everything: one byte buffer, lines as slices into it
    var data: std.ArrayList(u8) = .empty;
    var starts: std.ArrayList(usize) = .empty; // [start, end) pairs flattened
    var status: u8 = 0;
    for (files.items) |name| {
        var in = openForSort(name, "cannot read") orelse {
            status = 2;
            continue;
        };
        defer io.closeInput(in);
        var line_start = data.items.len;
        while (true) {
            const more = in.fill() catch {
                sys.eprint("sort: read failed: {s}: {s}\n", .{ name, sys.strerror(sys.last) });
                return 2;
            };
            if (!more) break;
            data.appendSlice(ctx.gpa, in.chunk()) catch return 2;
            in.consume(in.chunk().len);
        }
        var i = line_start;
        while (i < data.items.len) : (i += 1) {
            if (data.items[i] == '\n') {
                starts.append(ctx.gpa, line_start) catch return 2;
                starts.append(ctx.gpa, i) catch return 2;
                line_start = i + 1;
            }
        }
        if (line_start < data.items.len) { // a last line without a newline still counts as a line
            starts.append(ctx.gpa, line_start) catch return 2;
            starts.append(ctx.gpa, data.items.len) catch return 2;
        }
    }
    if (status != 0) return 2;
    const n = starts.items.len / 2;
    const lines = ctx.gpa.alloc(Line, n) catch return 2;
    for (0..n) |i| lines[i] = data.items[starts.items[2 * i]..starts.items[2 * i + 1]];

    const Ctx2 = *const Settings;
    const lt = struct {
        fn f(s: Ctx2, a: Line, b: Line) bool {
            return lineOrder(s, a, b) == .lt;
        }
    }.f;
    if (zu.config.bug.len > 0 and std.mem.eql(u8, zu.config.bug, "sort_unstable")) {
        std.sort.pdq(Line, lines, &settings, lt);
    } else std.mem.sort(Line, lines, &settings, lt);

    var sink: ?Sink = null;
    if (out_file) |path| {
        const rc = sys.openWrite(path);
        if (sys.errno(rc) != .SUCCESS) {
            sys.eprint("sort: open failed: {s}: {s}\n", .{ path, sys.strerror(sys.errno(rc)) });
            return 2;
        }
        sink = .{ .fd = @intCast(rc) };
    }
    var prev: ?Line = null;
    for (lines) |l| {
        if (unique) {
            if (prev) |q| if (keyOrder(&settings, q, l) == .eq) continue;
            prev = l;
        }
        if (sink) |*sk| sk.line(l) else {
            ctx.out.write(l);
            ctx.out.byte('\n');
        }
    }
    if (sink) |*sk| sk.close();
    return 0;
}

const Sink = struct {
    fd: i32,
    buf: [8192]u8 = undefined,
    len: usize = 0,

    fn line(s: *Sink, l: Line) void {
        if (l.len + 1 > s.buf.len - s.len) s.flush();
        if (l.len + 1 > s.buf.len) {
            sys.writeAll(s.fd, l) catch {};
            sys.writeAll(s.fd, "\n") catch {};
            return;
        }
        @memcpy(s.buf[s.len..][0..l.len], l);
        s.buf[s.len + l.len] = '\n';
        s.len += l.len + 1;
    }
    fn flush(s: *Sink) void {
        sys.writeAll(s.fd, s.buf[0..s.len]) catch {};
        s.len = 0;
    }
    fn close(s: *Sink) void {
        s.flush();
        sys.close(s.fd);
    }
};

fn openForSort(name: cli.Arg, what: []const u8) ?io.Input {
    if (std.mem.eql(u8, name, "-")) return .{ .fd = 0, .buf = &io.shared_buf };
    const rc = sys.open(name);
    const e = sys.errno(rc);
    if (e != .SUCCESS) {
        sys.eprint("sort: {s}: {s}: {s}\n", .{ what, name, sys.strerror(e) });
        return null;
    }
    return .{ .fd = @intCast(rc), .buf = &io.shared_buf };
}

/// -c: report the first line that is out of order; status 1 (and 0 when the input is sorted).
fn checkOrder(ctx: *zu.Ctx, s: *const Settings, name: cli.Arg) u8 {
    var in = openForSort(name, "open failed") orelse return 2;
    defer io.closeInput(in);
    var prev: std.ArrayList(u8) = .empty;
    var cur: std.ArrayList(u8) = .empty;
    var nl = false;
    var no: u64 = 0;
    while (in.readLine(ctx.gpa, &cur, &nl) catch return 2) {
        no += 1;
        if (no > 1) {
            const o = lineOrder(s, prev.items, cur.items);
            if (o == .gt or (s.unique and o == .eq)) {
                sys.eprint("sort: {s}:{d}: disorder: {s}\n", .{ name, no, cur.items });
                return 1;
            }
        }
        std.mem.swap(std.ArrayList(u8), &prev, &cur);
    }
    return 0;
}

test "numeric order reads numbers the way sort -n does" {
    try std.testing.expectEqual(std.math.Order.lt, numOrder("9", "10"));
    try std.testing.expectEqual(std.math.Order.lt, numOrder("-3", "2"));
    try std.testing.expectEqual(std.math.Order.eq, numOrder("007", "7.0"));
    try std.testing.expectEqual(std.math.Order.eq, numOrder("abc", "0"));
    try std.testing.expectEqual(std.math.Order.lt, numOrder("-10", "-9"));
    try std.testing.expectEqual(std.math.Order.gt, numOrder("  8", "7"));
}

test "keys" {
    const k = parseKey("2,3n").?;
    try std.testing.expectEqual(@as(u64, 2), k.sf);
    try std.testing.expectEqual(@as(u64, 3), k.ef);
    try std.testing.expect(parseKey("1,2x") == null);
    try std.testing.expectEqualStrings("10 y", keyText("a 10 y", .{ .sf = 2, .sc = 0, .ef = 0, .ec = 0, .o = .{} }, null, .{ .b = true }));
}
