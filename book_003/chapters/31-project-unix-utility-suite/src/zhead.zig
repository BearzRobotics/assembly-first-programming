//! zhead: print the first lines (-n N, default 10) or bytes (-c N) of each file. Reads only what it needs: `yes | zhead -n 3` ends.
const std = @import("std");
const sys = @import("sys");
const cli = @import("cli");

const table = [_]cli.Opt{
    .{ .short = 'n', .long = "lines", .arg = true },
    .{ .short = 'c', .long = "bytes", .arg = true },
    .{ .short = 'q', .long = "quiet" },
    .{ .short = 'v', .long = "verbose" },
    .{ .long = "help" },
};

const help =
    \\Usage: zhead [OPTION]... [FILE]...
    \\Print the first 10 lines of each FILE to standard output.
    \\
    \\  -n, --lines=N     print the first N lines instead of the first 10
    \\  -c, --bytes=N     print the first N bytes of each file
    \\  -q, --quiet       never print headers giving file names
    \\  -v, --verbose     always print headers giving file names
    \\      --help        display this help and exit
    \\
    \\With more than one FILE, precede each with a header. With no FILE, or when FILE is -, read standard input.
    \\
;

const Mode = enum { lines, bytes };

/// How much of `chunk` belongs to the output when `remaining` more lines (or bytes) are wanted; updates `remaining`.
/// Returns the number of bytes to write. When `remaining` reaches 0 the caller stops reading.
fn take(mode: Mode, chunk: []const u8, remaining: *u64) usize {
    switch (mode) {
        .bytes => {
            const n: usize = @intCast(@min(@as(u64, chunk.len), remaining.*));
            remaining.* -= n;
            return n;
        },
        .lines => {
            var i: usize = 0;
            while (remaining.* > 0 and i < chunk.len) : (i += 1) {
                if (chunk[i] == '\n') remaining.* -= 1;
            }
            return i;
        },
    }
}

pub fn main(init: std.process.Init) void {
    var out: cli.Out = .{};
    var files: std.ArrayList([]const u8) = .empty;
    const gpa = init.arena.allocator();
    var mode: Mode = .lines;
    var count: u64 = 10;
    var quiet = false;
    var verbose = false;
    var p = cli.Parser.init("zhead", &table, cli.argv(init));
    while (p.next() catch cli.exit(2)) |item| switch (item) {
        .operand => |a| files.append(gpa, a) catch cli.exit(1),
        .opt => |o| switch (o.index) {
            0, 1 => {
                mode = if (o.index == 0) .lines else .bytes;
                count = cli.parseCount(o.arg.?) orelse {
                    cli.eprint("zhead: invalid number of {s}: '{s}'\n", .{ if (o.index == 0) "lines" else "bytes", o.arg.? });
                    cli.exit(2);
                };
            },
            2 => {
                quiet = true;
                verbose = false;
            },
            3 => {
                verbose = true;
                quiet = false;
            },
            else => {
                out.write(help);
                out.flush();
                cli.exit(0);
            },
        },
    };
    if (files.items.len == 0) files.append(gpa, "-") catch cli.exit(1);
    const headers = !quiet and (verbose or files.items.len > 1);

    var status: u8 = 0;
    var first = true;
    var buf: [65536]u8 = undefined;
    for (files.items) |path| {
        const src = cli.Source.open(path) catch |e| {
            out.flush();
            cli.eprint("zhead: cannot open '{s}' for reading: {s}\n", .{ path, cli.strerror(e) });
            status = 1;
            continue;
        };
        defer src.close();
        if (headers) {
            out.print("{s}==> {s} <==\n", .{ if (first) "" else "\n", if (src.is_stdin) "standard input" else path });
        }
        first = false;
        var remaining = count;
        while (remaining > 0) {
            const n = src.read(&buf) catch |e| {
                out.flush();
                cli.eprint("zhead: error reading '{s}': {s}\n", .{ path, cli.strerror(e) });
                status = 1;
                break;
            };
            if (n == 0) break;
            out.write(buf[0..take(mode, buf[0..n], &remaining)]);
        }
    }
    out.flush();
    cli.exit(status);
}

test "take: lines stop after the Nth newline, bytes after N bytes" {
    var r: u64 = 2;
    try std.testing.expectEqual(@as(usize, 4), take(.lines, "a\nb\nc\n", &r));
    try std.testing.expectEqual(@as(u64, 0), r);
    r = 5;
    try std.testing.expectEqual(@as(usize, 3), take(.lines, "a\nb", &r)); // not enough: all of it, still 4 wanted
    try std.testing.expectEqual(@as(u64, 4), r);
    r = 4;
    try std.testing.expectEqual(@as(usize, 3), take(.bytes, "abc", &r));
    try std.testing.expectEqual(@as(u64, 1), r);
}
