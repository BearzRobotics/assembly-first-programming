//! zuniq (the independent challenge): collapse adjacent identical lines. -c prefixes each line with its count, -d prints only
//! the lines that were repeated, -i compares ignoring ASCII case. It reuses the suite's cli.zig.
const std = @import("std");
const sys = @import("sys");
const cli = @import("cli");

const table = [_]cli.Opt{
    .{ .short = 'c', .long = "count" },
    .{ .short = 'd', .long = "repeated" },
    .{ .short = 'i', .long = "ignore-case" },
    .{ .long = "help" },
};

const help =
    \\Usage: zuniq [OPTION]... [FILE]
    \\Write the lines of FILE (or standard input) to standard output, collapsing each run of identical adjacent lines to one.
    \\
    \\  -c, --count        prefix each line with the number of times it occurred
    \\  -d, --repeated     print only the lines that occurred more than once
    \\  -i, --ignore-case  ignore differences in case (ASCII letters) when comparing
    \\      --help         display this help and exit
    \\
;

const Uniq = struct {
    count_flag: bool,
    dup_only: bool,
    ignore_case: bool,
    gpa: std.mem.Allocator,
    prev: std.ArrayList(u8) = .empty,
    line: std.ArrayList(u8) = .empty,
    have_prev: bool = false,
    run: u64 = 0,

    fn feed(u: *Uniq, chunk: []const u8, out: anytype) void {
        var rest = chunk;
        while (rest.len > 0) {
            if (std.mem.indexOfScalar(u8, rest, '\n')) |nl| {
                u.line.appendSlice(u.gpa, rest[0..nl]) catch cli.exit(1);
                u.endLine(out);
                rest = rest[nl + 1 ..];
            } else {
                u.line.appendSlice(u.gpa, rest) catch cli.exit(1);
                return;
            }
        }
    }

    fn same(u: *Uniq, a: []const u8, b: []const u8) bool {
        if (!u.ignore_case) return std.mem.eql(u8, a, b);
        return std.ascii.eqlIgnoreCase(a, b);
    }

    fn endLine(u: *Uniq, out: anytype) void {
        if (u.have_prev and u.same(u.prev.items, u.line.items)) {
            u.run += 1;
        } else {
            u.emit(out);
            std.mem.swap(std.ArrayList(u8), &u.prev, &u.line);
            u.have_prev = true;
            u.run = 1;
        }
        u.line.clearRetainingCapacity();
    }

    fn emit(u: *Uniq, out: anytype) void {
        if (!u.have_prev) return;
        if (u.dup_only and u.run < 2) return;
        if (u.count_flag) out.print("{d: >7} ", .{u.run});
        out.write(u.prev.items);
        out.byte('\n');
    }

    fn finish(u: *Uniq, out: anytype) void {
        if (u.line.items.len > 0) u.endLine(out);
        u.emit(out);
    }
};

pub fn main(init: std.process.Init) void {
    var out: cli.Out = .{};
    const gpa = init.arena.allocator();
    var u: Uniq = .{ .count_flag = false, .dup_only = false, .ignore_case = false, .gpa = gpa };
    var files: std.ArrayList([]const u8) = .empty;
    var p = cli.Parser.init("zuniq", &table, cli.argv(init));
    while (p.next() catch cli.exit(2)) |item| switch (item) {
        .operand => |a| files.append(gpa, a) catch cli.exit(1),
        .opt => |o| switch (o.index) {
            0 => u.count_flag = true,
            1 => u.dup_only = true,
            2 => u.ignore_case = true,
            else => {
                out.write(help);
                out.flush();
                cli.exit(0);
            },
        },
    };
    if (files.items.len > 1) {
        cli.eprint("zuniq: extra operand '{s}'\nTry 'zuniq --help' for more information.\n", .{files.items[1]});
        cli.exit(2);
    }
    const path = if (files.items.len == 1) files.items[0] else "-";
    const src = cli.Source.open(path) catch |e| {
        cli.eprint("zuniq: {s}: {s}\n", .{ path, cli.strerror(e) });
        cli.exit(1);
    };
    var buf: [65536]u8 = undefined;
    var status: u8 = 0;
    while (true) {
        const n = src.read(&buf) catch |e| {
            out.flush();
            cli.eprint("zuniq: {s}: {s}\n", .{ path, cli.strerror(e) });
            status = 1;
            break;
        };
        if (n == 0) break;
        u.feed(buf[0..n], &out);
    }
    u.finish(&out);
    out.flush();
    cli.exit(status);
}

test "runs, counts and the last line without a newline" {
    var out: cli.ListOut = .{ .gpa = std.testing.allocator };
    defer out.list.deinit(std.testing.allocator);
    var u: Uniq = .{ .count_flag = true, .dup_only = false, .ignore_case = true, .gpa = std.testing.allocator };
    defer u.prev.deinit(std.testing.allocator);
    defer u.line.deinit(std.testing.allocator);
    u.feed("a\nA\nb\nb\nb\nc", &out);
    u.finish(&out);
    try std.testing.expectEqualStrings("      2 a\n      3 b\n      1 c\n", out.list.items);
}
