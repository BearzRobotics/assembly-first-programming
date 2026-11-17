//! zcat: concatenate files (or standard input) to standard output; -n numbers the lines, -s squeezes repeated empty lines.
const std = @import("std");
const sys = @import("sys");
const cli = @import("cli");

const table = [_]cli.Opt{
    .{ .short = 'n', .long = "number" },
    .{ .short = 's', .long = "squeeze-blank" },
    .{ .long = "help" },
};

const help =
    \\Usage: zcat [OPTION]... [FILE]...
    \\Concatenate FILE(s), or standard input, to standard output.
    \\
    \\  -n, --number          number all output lines
    \\  -s, --squeeze-blank   suppress repeated empty output lines
    \\      --help            display this help and exit
    \\
    \\With no FILE, or when FILE is -, read standard input.
    \\
;

/// The state that survives from one chunk, and one file, to the next: the output is one stream.
const State = struct {
    number: bool = false,
    squeeze: bool = false,
    at_line_start: bool = true,
    prev_empty: bool = false, // the last line written was an empty one
    line_no: u64 = 0,
};

/// Copy one chunk of input to the output, numbering and squeezing as asked.
fn feed(st: *State, chunk: []const u8, out: anytype) void {
    if (!st.number and !st.squeeze) return out.write(chunk);
    for (chunk) |c| {
        if (st.at_line_start) {
            if (c == '\n') {
                if (st.squeeze and st.prev_empty) continue; // a second empty line in a row: drop it
                if (st.number) numberLine(st, out);
                out.byte('\n');
                st.prev_empty = true;
                continue;
            }
            if (st.number) numberLine(st, out);
            st.at_line_start = false;
            st.prev_empty = false;
        }
        out.byte(c);
        if (c == '\n') st.at_line_start = true;
    }
}

fn numberLine(st: *State, out: anytype) void {
    st.line_no += 1;
    out.print("{d: >6}\t", .{st.line_no});
}

pub fn main(init: std.process.Init) void {
    var out: cli.Out = .{};
    var st: State = .{};
    var files: std.ArrayList([]const u8) = .empty;
    const gpa = init.arena.allocator();
    var p = cli.Parser.init("zcat", &table, cli.argv(init));
    while (p.next() catch cli.exit(2)) |item| switch (item) {
        .operand => |a| files.append(gpa, a) catch cli.exit(1),
        .opt => |o| switch (o.index) {
            0 => st.number = true,
            1 => st.squeeze = true,
            else => {
                out.write(help);
                out.flush();
                cli.exit(0);
            },
        },
    };
    if (files.items.len == 0) files.append(gpa, "-") catch cli.exit(1);

    var status: u8 = 0;
    var buf: [65536]u8 = undefined;
    for (files.items) |path| {
        const src = cli.Source.open(path) catch |e| {
            out.flush();
            cli.eprint("zcat: {s}: {s}\n", .{ path, cli.strerror(e) });
            status = 1;
            continue;
        };
        defer src.close();
        while (true) {
            const n = src.read(&buf) catch |e| {
                out.flush();
                cli.eprint("zcat: {s}: {s}\n", .{ path, cli.strerror(e) });
                status = 1;
                break;
            };
            if (n == 0) break;
            feed(&st, buf[0..n], &out);
        }
    }
    out.flush();
    cli.exit(status);
}

fn run(input: []const u8, number: bool, squeeze: bool) ![]u8 {
    var out: cli.ListOut = .{ .gpa = std.testing.allocator };
    var st: State = .{ .number = number, .squeeze = squeeze };
    feed(&st, input, &out);
    return out.list.toOwnedSlice(std.testing.allocator);
}

test "plain copy" {
    const r = try run("a\nb", false, false);
    defer std.testing.allocator.free(r);
    try std.testing.expectEqualStrings("a\nb", r);
}

test "numbering counts empty lines and leaves a last line without newline unterminated" {
    const r = try run("a\n\nb", true, false);
    defer std.testing.allocator.free(r);
    try std.testing.expectEqualStrings("     1\ta\n     2\t\n     3\tb", r);
}

test "squeeze keeps one empty line of a run, and numbering skips the dropped ones" {
    const r = try run("a\n\n\n\nb\n", true, true);
    defer std.testing.allocator.free(r);
    try std.testing.expectEqualStrings("     1\ta\n     2\t\n     3\tb\n", r);
}
