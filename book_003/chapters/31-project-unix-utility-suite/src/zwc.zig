//! zwc: count lines, words and bytes. Counts are separated by one space, with no padding, in the order lines words bytes.
const std = @import("std");
const sys = @import("sys");
const cli = @import("cli");

const table = [_]cli.Opt{
    .{ .short = 'l', .long = "lines" },
    .{ .short = 'w', .long = "words" },
    .{ .short = 'c', .long = "bytes" },
    .{ .long = "help" },
};

const help =
    \\Usage: zwc [OPTION]... [FILE]...
    \\Print line, word and byte counts for each FILE, and a total line if there is more than one FILE.
    \\
    \\  -l, --lines   print the line counts
    \\  -w, --words   print the word counts
    \\  -c, --bytes   print the byte counts
    \\      --help    display this help and exit
    \\
    \\With no option, print all three. A word is a run of bytes that are not white space (space, \t \n \v \f \r).
    \\With no FILE, or when FILE is -, read standard input.
    \\
;

const Counts = struct {
    lines: u64 = 0,
    words: u64 = 0,
    bytes: u64 = 0,
    in_word: bool = false,

    fn add(c: *Counts, chunk: []const u8) void {
        c.bytes += chunk.len;
        for (chunk) |b| {
            if (b == '\n') c.lines += 1;
            const space = b == ' ' or (b >= '\t' and b <= '\r');
            if (space) {
                c.in_word = false;
            } else if (!c.in_word) {
                c.in_word = true;
                c.words += 1;
            }
        }
    }
};

fn show(out: anytype, c: Counts, sel: [3]bool, name: ?[]const u8) void {
    var sep = false;
    const vals = [3]u64{ c.lines, c.words, c.bytes };
    for (vals, sel) |v, on| {
        if (!on) continue;
        if (sep) out.byte(' ');
        out.print("{d}", .{v});
        sep = true;
    }
    if (name) |n| out.print(" {s}", .{n});
    out.byte('\n');
}

pub fn main(init: std.process.Init) void {
    var out: cli.Out = .{};
    var files: std.ArrayList([]const u8) = .empty;
    const gpa = init.arena.allocator();
    var sel = [3]bool{ false, false, false };
    var p = cli.Parser.init("zwc", &table, cli.argv(init));
    while (p.next() catch cli.exit(2)) |item| switch (item) {
        .operand => |a| files.append(gpa, a) catch cli.exit(1),
        .opt => |o| switch (o.index) {
            0, 1, 2 => sel[o.index] = true,
            else => {
                out.write(help);
                out.flush();
                cli.exit(0);
            },
        },
    };
    if (!sel[0] and !sel[1] and !sel[2]) sel = .{ true, true, true };
    const named = files.items.len > 0;
    if (!named) files.append(gpa, "-") catch cli.exit(1);

    var status: u8 = 0;
    var total: Counts = .{};
    var buf: [65536]u8 = undefined;
    for (files.items) |path| {
        const src = cli.Source.open(path) catch |e| {
            out.flush();
            cli.eprint("zwc: {s}: {s}\n", .{ path, cli.strerror(e) });
            status = 1;
            continue;
        };
        defer src.close();
        var c: Counts = .{};
        var failed = false;
        while (true) {
            const n = src.read(&buf) catch |e| {
                out.flush();
                cli.eprint("zwc: {s}: {s}\n", .{ path, cli.strerror(e) });
                status = 1;
                failed = true;
                break;
            };
            if (n == 0) break;
            c.add(buf[0..n]);
        }
        if (failed) continue;
        show(&out, c, sel, if (named) path else null);
        total.lines += c.lines;
        total.words += c.words;
        total.bytes += c.bytes;
    }
    if (files.items.len > 1) show(&out, total, sel, "total");
    out.flush();
    cli.exit(status);
}

test "counts across chunk boundaries" {
    var c: Counts = .{};
    c.add("hel");
    c.add("lo wor");
    c.add("ld\n\n  x");
    try std.testing.expectEqual(@as(u64, 2), c.lines);
    try std.testing.expectEqual(@as(u64, 3), c.words);
    try std.testing.expectEqual(@as(u64, 16), c.bytes);
}

test "output format" {
    var out: cli.ListOut = .{ .gpa = std.testing.allocator };
    defer out.list.deinit(std.testing.allocator);
    show(&out, .{ .lines = 1, .words = 2, .bytes = 3 }, .{ true, false, true }, "f");
    try std.testing.expectEqualStrings("1 3 f\n", out.list.items);
}
