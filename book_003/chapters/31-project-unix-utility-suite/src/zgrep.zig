//! zgrep: print the lines that contain a fixed string. -i ignores ASCII case, -v selects the other lines, -n numbers them,
//! -c counts them. Exit status 0: something selected; 1: nothing; 2: an error. (A pattern is a string, not a regular expression.)
const std = @import("std");
const sys = @import("sys");
const cli = @import("cli");

const table = [_]cli.Opt{
    .{ .short = 'i', .long = "ignore-case" },
    .{ .short = 'v', .long = "invert-match" },
    .{ .short = 'n', .long = "line-number" },
    .{ .short = 'c', .long = "count" },
    .{ .long = "help" },
};

const help =
    \\Usage: zgrep [OPTION]... PATTERN [FILE]...
    \\Print the lines of each FILE that contain the string PATTERN (a fixed string, not a regular expression).
    \\
    \\  -i, --ignore-case   ignore case (ASCII letters only)
    \\  -v, --invert-match  select the lines that do not contain PATTERN
    \\  -n, --line-number   prefix each line with its line number
    \\  -c, --count         print only the number of selected lines of each FILE
    \\      --help          display this help and exit
    \\
    \\With more than one FILE, prefix each output line with the file name. With no FILE, or when FILE is -, read standard input.
    \\Exit status: 0 if a line was selected, 1 if none was, 2 if an error occurred.
    \\
;

const Opts = struct { ignore_case: bool = false, invert: bool = false, number: bool = false, count: bool = false };

fn lower(c: u8) u8 {
    return if (c >= 'A' and c <= 'Z') c + 32 else c;
}

/// Does `line` contain `pattern`? With ignore_case, `pattern` must already be lower case.
fn contains(line: []const u8, pattern: []const u8, ignore_case: bool) bool {
    if (!ignore_case) return std.mem.indexOf(u8, line, pattern) != null;
    if (pattern.len > line.len) return false;
    var i: usize = 0;
    while (i + pattern.len <= line.len) : (i += 1) {
        var j: usize = 0;
        while (j < pattern.len and lower(line[i + j]) == pattern[j]) j += 1;
        if (j == pattern.len) return true;
    }
    return false;
}

/// The per-file scanner: collects bytes until a newline, then decides about the whole line.
const Scanner = struct {
    o: Opts,
    pattern: []const u8,
    prefix: ?[]const u8, // the file name, when more than one file is searched
    line: std.ArrayList(u8) = .empty,
    line_no: u64 = 0,
    selected: u64 = 0,
    gpa: std.mem.Allocator,

    fn feed(s: *Scanner, chunk: []const u8, out: anytype) void {
        var rest = chunk;
        while (rest.len > 0) {
            if (std.mem.indexOfScalar(u8, rest, '\n')) |nl| {
                s.line.appendSlice(s.gpa, rest[0..nl]) catch cli.exit(1);
                s.endLine(out);
                rest = rest[nl + 1 ..];
            } else {
                s.line.appendSlice(s.gpa, rest) catch cli.exit(1);
                return;
            }
        }
    }

    /// At end of file: a last line without a newline still counts (and is printed with one).
    fn finish(s: *Scanner, out: anytype) void {
        if (s.line.items.len > 0) s.endLine(out);
    }

    fn endLine(s: *Scanner, out: anytype) void {
        s.line_no += 1;
        const hit = contains(s.line.items, s.pattern, s.o.ignore_case) != s.o.invert;
        if (hit) {
            s.selected += 1;
            if (!s.o.count) {
                if (s.prefix) |f| out.print("{s}:", .{f});
                if (s.o.number) out.print("{d}:", .{s.line_no});
                out.write(s.line.items);
                out.byte('\n');
            }
        }
        s.line.clearRetainingCapacity();
    }
};

pub fn main(init: std.process.Init) void {
    var out: cli.Out = .{};
    var operands: std.ArrayList([]const u8) = .empty;
    const gpa = init.arena.allocator();
    var o: Opts = .{};
    var p = cli.Parser.init("zgrep", &table, cli.argv(init));
    while (p.next() catch cli.exit(2)) |item| switch (item) {
        .operand => |a| operands.append(gpa, a) catch cli.exit(1),
        .opt => |opt| switch (opt.index) {
            0 => o.ignore_case = true,
            1 => o.invert = true,
            2 => o.number = true,
            3 => o.count = true,
            else => {
                out.write(help);
                out.flush();
                cli.exit(0);
            },
        },
    };
    if (operands.items.len == 0) {
        cli.eprint("Usage: zgrep [OPTION]... PATTERN [FILE]...\nTry 'zgrep --help' for more information.\n", .{});
        cli.exit(2);
    }
    var pattern = operands.items[0];
    if (o.ignore_case) {
        const l = gpa.dupe(u8, pattern) catch cli.exit(1);
        for (l) |*c| c.* = lower(c.*);
        pattern = l;
    }
    var files: []const []const u8 = operands.items[1..];
    const several = files.len > 1;
    if (files.len == 0) files = &.{"-"};

    var status: u8 = 1;
    var error_seen = false;
    var buf: [65536]u8 = undefined;
    for (files) |path| {
        const src = cli.Source.open(path) catch |e| {
            out.flush();
            cli.eprint("zgrep: {s}: {s}\n", .{ path, cli.strerror(e) });
            error_seen = true;
            continue;
        };
        defer src.close();
        var s: Scanner = .{
            .o = o,
            .pattern = pattern,
            .prefix = if (several) (if (src.is_stdin) "(standard input)" else path) else null,
            .gpa = gpa,
        };
        while (true) {
            const n = src.read(&buf) catch |e| {
                out.flush();
                cli.eprint("zgrep: {s}: {s}\n", .{ path, cli.strerror(e) });
                error_seen = true;
                break;
            };
            if (n == 0) break;
            s.feed(buf[0..n], &out);
        }
        s.finish(&out);
        if (o.count) {
            if (s.prefix) |f| out.print("{s}:", .{f});
            out.print("{d}\n", .{s.selected});
        }
        if (s.selected > 0) status = 0;
    }
    out.flush();
    cli.exit(if (error_seen) 2 else status);
}

test "contains: exact and ignoring case" {
    try std.testing.expect(contains("the Quick fox", "Quick", false));
    try std.testing.expect(!contains("the Quick fox", "quick", false));
    try std.testing.expect(contains("the Quick fox", "quick", true));
    try std.testing.expect(contains("anything", "", false)); // the empty pattern matches every line
    try std.testing.expect(!contains("ab", "abc", true));
}

test "scanner: lines split across chunks, last line without newline" {
    var out: cli.ListOut = .{ .gpa = std.testing.allocator };
    defer out.list.deinit(std.testing.allocator);
    var s: Scanner = .{ .o = .{ .number = true }, .pattern = "b", .prefix = null, .gpa = std.testing.allocator };
    defer s.line.deinit(std.testing.allocator);
    s.feed("a\nab", &out);
    s.feed("c\nx\nb", &out);
    s.finish(&out);
    try std.testing.expectEqualStrings("2:abc\n4:b\n", out.list.items);
    try std.testing.expectEqual(@as(u64, 2), s.selected);
}
