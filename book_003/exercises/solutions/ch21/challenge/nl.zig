//! nl [-b a|t|n] [-n ln|rn|rz] [-w N] [-s STRING] [-v N] [-i N] [FILE...]: number lines.
//! The independent challenge of Chapter 21 (solution). Default: number the non-empty lines (-b t), right-aligned in 6 columns
//! (-n rn -w 6), a tab after the number (-s), starting at 1 (-v 1) in steps of 1 (-i 1). A line that is not numbered gets
//! blanks as wide as a number plus the separator. Section delimiters (\:\:\:) are not implemented.
const std = @import("std");
const zu = @import("zu.zig");
const cli = zu.cli;
const io = zu.io;
const sys = zu.sys;

const specs = [_]cli.Spec{
    .{ .short = 'b', .long = "body-numbering", .arg = true },
    .{ .short = 'n', .long = "number-format", .arg = true },
    .{ .short = 'w', .long = "number-width", .arg = true },
    .{ .short = 's', .long = "number-separator", .arg = true },
    .{ .short = 'v', .long = "starting-line-number", .arg = true },
    .{ .short = 'i', .long = "line-increment", .arg = true },
    .{ .long = "help" },
};

pub fn run(ctx: *zu.Ctx) u8 {
    var style: u8 = 't';
    var format: []const u8 = "rn";
    var width: usize = 6;
    var sep: []const u8 = "\t";
    var next: i64 = 1;
    var incr: i64 = 1;
    var files: std.ArrayList(cli.Arg) = .empty;
    var p: cli.Parser = .{ .tool = ctx.tool, .specs = &specs, .args = ctx.args };
    while (p.next() catch return 1) |ev| switch (ev) {
        .operand => |a| files.append(ctx.arena, a) catch return 1,
        .opt => |o| switch (o.idx) {
            0 => {
                if (o.arg.len != 1 or std.mem.indexOfScalar(u8, "atn", o.arg[0]) == null) {
                    sys.eprint("nl: invalid body numbering style: '{s}'\n", .{o.arg});
                    return 1;
                }
                style = o.arg[0];
            },
            1 => {
                if (!(std.mem.eql(u8, o.arg, "ln") or std.mem.eql(u8, o.arg, "rn") or std.mem.eql(u8, o.arg, "rz"))) {
                    sys.eprint("nl: invalid line numbering format: '{s}'\n", .{o.arg});
                    return 1;
                }
                format = o.arg;
            },
            2 => width = @intCast(cli.parseCount(o.arg) orelse {
                sys.eprint("nl: invalid line number field width: '{s}'\n", .{o.arg});
                return 1;
            }),
            3 => sep = o.arg,
            4 => next = std.fmt.parseInt(i64, o.arg, 10) catch {
                sys.eprint("nl: invalid starting line number: '{s}'\n", .{o.arg});
                return 1;
            },
            5 => incr = std.fmt.parseInt(i64, o.arg, 10) catch {
                sys.eprint("nl: invalid line number increment: '{s}'\n", .{o.arg});
                return 1;
            },
            else => {
                ctx.out.write("usage: nl [-b a|t|n] [-n ln|rn|rz] [-w N] [-s STRING] [-v N] [-i N] [FILE]...\n");
                return 0;
            },
        },
    };
    if (files.items.len == 0) files.append(ctx.arena, "-") catch return 1;
    var status: u8 = 0;
    var line: std.ArrayList(u8) = .empty;
    var has_nl = false;
    for (files.items) |name| {
        var in = io.openOperand(ctx.tool, name) orelse {
            status = 1;
            continue;
        };
        defer io.closeInput(in);
        while (in.readLine(ctx.gpa, &line, &has_nl) catch {
            io.readError(ctx.tool, name);
            status = 1;
            break;
        }) {
            const numbered = style == 'a' or (style == 't' and line.items.len > 0);
            if (numbered) {
                var tmp: [32]u8 = undefined;
                const num = std.fmt.bufPrint(&tmp, "{d}", .{next}) catch unreachable;
                const pad = width -| num.len;
                if (std.mem.eql(u8, format, "ln")) {
                    ctx.out.write(num);
                    for (0..pad) |_| ctx.out.byte(' ');
                } else if (std.mem.eql(u8, format, "rz")) {
                    for (0..pad) |_| ctx.out.byte('0');
                    ctx.out.write(num);
                } else {
                    for (0..pad) |_| ctx.out.byte(' ');
                    ctx.out.write(num);
                }
                ctx.out.write(sep);
                next += incr;
            } else {
                for (0..width + sep.len) |_| ctx.out.byte(' ');
            }
            ctx.out.write(line.items);
            ctx.out.byte('\n');
        }
    }
    return status;
}
