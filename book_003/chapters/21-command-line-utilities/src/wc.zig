//! wc [-lwcmL] [FILE...]: count lines (newline bytes), words (runs of non-space bytes), bytes, characters, longest line.
//! Column layout is the part people get wrong: every number is right-aligned in a field as wide as the digits of the
//! largest possible value, where that is the total size of the regular files named; 7 when an operand is standard input from a
//! pipe, a device or a directory; and no padding at all for one file and one count.
//! Locale: -m counts UTF-8 characters only when LC_ALL, LC_CTYPE or LANG names a UTF-8 locale; otherwise it counts bytes (as in
//! the C locale). Invalid UTF-8 is counted byte by byte here; GNU wc follows mbrtowc and may differ. -L treats a tab as
//! advancing to the next multiple of 8 and counts only printable ASCII bytes (C locale rules).
const std = @import("std");
const zu = @import("zu.zig");
const cli = zu.cli;
const io = zu.io;
const sys = zu.sys;
const linux = std.os.linux;

const specs = [_]cli.Spec{
    .{ .short = 'l', .long = "lines" },
    .{ .short = 'w', .long = "words" },
    .{ .short = 'c', .long = "bytes" },
    .{ .short = 'm', .long = "chars" },
    .{ .short = 'L', .long = "max-line-length" },
    .{ .long = "help" },
};

const Counts = struct {
    lines: u64 = 0,
    words: u64 = 0,
    chars: u64 = 0,
    bytes: u64 = 0,
    maxlen: u64 = 0,

    fn add(t: *Counts, c: Counts) void {
        t.lines += c.lines;
        t.words += c.words;
        t.chars += c.chars;
        t.bytes += c.bytes;
        t.maxlen = @max(t.maxlen, c.maxlen);
    }
};

const Scan = struct {
    c: Counts = .{},
    in_word: bool = false,
    linepos: u64 = 0,
    utf8: bool,

    fn feed(s: *Scan, chunk: []const u8) void {
        s.c.bytes += chunk.len;
        for (chunk) |b| {
            if (!s.utf8 or (b & 0xC0) != 0x80) s.c.chars += 1;
            switch (b) {
                '\n' => {
                    s.c.lines += 1;
                    s.endLine();
                    s.in_word = false;
                },
                '\r', 0x0c => {
                    s.endLine();
                    s.in_word = false;
                },
                '\t' => {
                    s.linepos += 8 - (s.linepos % 8);
                    s.in_word = false;
                },
                ' ', 0x0b => {
                    s.linepos += 1;
                    s.in_word = false;
                },
                0xa0 => { // found by experiment: GNU wc in the C locale treats byte 0xA0 as a word separator too
                    s.in_word = false;
                },
                else => {
                    if (b >= 0x20 and b < 0x7f) s.linepos += 1;
                    if (!s.in_word) s.c.words += 1;
                    s.in_word = true;
                },
            }
        }
    }

    fn endLine(s: *Scan) void {
        s.c.maxlen = @max(s.c.maxlen, s.linepos);
        s.linepos = 0;
    }

    fn finish(s: *Scan) Counts {
        s.endLine();
        return s.c;
    }
};

fn isUtf8Locale(env: [:null]const ?[*:0]const u8) bool {
    const v = sys.environ("LC_ALL", env) orelse sys.environ("LC_CTYPE", env) orelse sys.environ("LANG", env) orelse return false;
    if (v.len == 0) return false;
    return std.ascii.findIgnoreCase(v, "utf-8") != null or std.ascii.findIgnoreCase(v, "utf8") != null;
}

fn statKind(path: ?[:0]const u8, fd: i32) ?struct { regular: bool, size: u64 } {
    var st: linux.Statx = undefined;
    const rc = if (path) |p|
        linux.statx(linux.AT.FDCWD, p.ptr, 0, .{ .SIZE = true, .TYPE = true }, &st)
    else
        linux.statx(fd, "", linux.AT.EMPTY_PATH, .{ .SIZE = true, .TYPE = true }, &st);
    if (linux.errno(rc) != .SUCCESS) return null;
    return .{ .regular = (st.mode & 0o170000) == 0o100000, .size = st.size };
}

fn numberWidth(files: []const cli.Arg) usize {
    var width: usize = 1;
    var minimum: usize = 1;
    var total: u64 = 0;
    for (files) |f| {
        const k = if (std.mem.eql(u8, f, "-")) statKind(null, 0) else statKind(f, -1);
        const kk = k orelse continue;
        if (kk.regular) total += kk.size else minimum = 7;
    }
    while (total >= 10) : (total /= 10) width += 1;
    return @max(width, minimum);
}

pub fn run(ctx: *zu.Ctx) u8 {
    var want_l = false;
    var want_w = false;
    var want_c = false;
    var want_m = false;
    var want_L = false;
    var files: std.ArrayList(cli.Arg) = .empty;
    var p: cli.Parser = .{ .tool = ctx.tool, .specs = &specs, .args = ctx.args };
    while (p.next() catch return 1) |ev| switch (ev) {
        .operand => |a| files.append(ctx.arena, a) catch return 1,
        .opt => |o| switch (o.idx) {
            0 => want_l = true,
            1 => want_w = true,
            2 => want_c = true,
            3 => want_m = true,
            4 => want_L = true,
            else => {
                ctx.out.write("usage: wc [-lwcmL] [FILE]...\nPrint line, word and byte counts for each FILE.\n");
                return 0;
            },
        },
    };
    if (!(want_l or want_w or want_c or want_m or want_L)) {
        want_l = true;
        want_w = true;
        want_c = true;
    }
    const implicit_stdin = files.items.len == 0;
    if (implicit_stdin) files.append(ctx.arena, "-") catch return 1;
    const utf8 = isUtf8Locale(ctx.env);
    const kinds: u32 = @as(u32, @intFromBool(want_l)) + @intFromBool(want_w) + @intFromBool(want_c) + @intFromBool(want_m) + @intFromBool(want_L);
    const width: usize = if (files.items.len == 1 and kinds == 1) 0 else numberWidth(files.items);

    var status: u8 = 0;
    var total: Counts = .{};
    for (files.items) |name| {
        var in = io.openOperand(ctx.tool, name) orelse {
            status = 1;
            continue;
        };
        defer io.closeInput(in);
        var scan: Scan = .{ .utf8 = utf8 };
        while (true) {
            const more = in.fill() catch {
                io.readError(ctx.tool, name);
                status = 1;
                break;
            };
            if (!more) break;
            const c = in.chunk();
            scan.feed(c);
            in.consume(c.len);
        }
        const counts = scan.finish();
        total.add(counts);
        show(ctx.out, counts, width, want_l, want_w, want_m, want_c, want_L);
        if (!implicit_stdin) ctx.out.print(" {s}", .{name});
        ctx.out.byte('\n');
    }
    if (files.items.len > 1) {
        show(ctx.out, total, width, want_l, want_w, want_m, want_c, want_L);
        ctx.out.write(" total\n");
    }
    return status;
}

fn show(out: *io.Out, c: Counts, width: usize, l: bool, w: bool, m: bool, b: bool, L: bool) void {
    var first = true;
    const vals = [_]struct { on: bool, v: u64 }{
        .{ .on = l, .v = c.lines },
        .{ .on = w, .v = c.words },
        .{ .on = m, .v = c.chars },
        .{ .on = b, .v = c.bytes },
        .{ .on = L, .v = c.maxlen },
    };
    for (vals) |x| {
        if (!x.on) continue;
        if (!first) out.byte(' ');
        first = false;
        var tmp: [32]u8 = undefined;
        const s = std.fmt.bufPrint(&tmp, "{d}", .{x.v}) catch unreachable;
        var pad = if (width > s.len) width - s.len else 0;
        while (pad > 0) : (pad -= 1) out.byte(' ');
        out.write(s);
    }
}

test "scan counts lines, words, bytes and the longest line" {
    var s: Scan = .{ .utf8 = false };
    s.feed("ab cd\n\tx\n");
    const c = s.finish();
    try std.testing.expectEqual(@as(u64, 2), c.lines);
    try std.testing.expectEqual(@as(u64, 3), c.words);
    try std.testing.expectEqual(@as(u64, 9), c.bytes);
    try std.testing.expectEqual(@as(u64, 9), c.maxlen); // tab to column 8, then x
}

test "utf8 characters" {
    var s: Scan = .{ .utf8 = true };
    s.feed("h\xc3\xa9llo\n"); // héllo: 5 characters, 6 bytes, plus the newline
    try std.testing.expectEqual(@as(u64, 6), s.c.chars);
    try std.testing.expectEqual(@as(u64, 7), s.c.bytes);
}
