//! cat [-nbsET] [FILE...]: copy the files, in order, to standard output.
//! With no formatting option the bytes are copied untouched, chunk by chunk; with one, the stream is processed byte by byte
//! as ONE stream (a file that lacks its final newline joins the first line of the next, as in GNU cat).
const std = @import("std");
const zu = @import("zu.zig");
const cli = zu.cli;
const io = zu.io;
const sys = zu.sys;

const specs = [_]cli.Spec{
    .{ .short = 'n', .long = "number" },
    .{ .short = 'b', .long = "number-nonblank" },
    .{ .short = 's', .long = "squeeze-blank" },
    .{ .short = 'E', .long = "show-ends" },
    .{ .short = 'T', .long = "show-tabs" },
    .{ .short = 'A', .long = "show-all" },
    .{ .short = 'u' },
    .{ .short = 'v', .long = "show-nonprinting" },
    .{ .long = "help" },
};

const Fmt = struct {
    number: bool = false,
    nonblank: bool = false,
    squeeze: bool = false,
    ends: bool = false,
    tabs: bool = false,
    nonprinting: bool = false,
    // state that lives across files
    bol: bool = true,
    blank_prev: bool = false,
    line_no: u64 = 0,

    fn plain(f: *const Fmt) bool {
        return !(f.number or f.nonblank or f.squeeze or f.ends or f.tabs or f.nonprinting);
    }

    fn feed(f: *Fmt, out: *io.Out, chunk: []const u8) void {
        for (chunk) |c| {
            if (c == '\n') {
                if (f.bol) { // an empty line
                    if (f.squeeze and f.blank_prev) continue;
                    f.blank_prev = true;
                    if (f.number and !f.nonblank) f.numberLine(out);
                }
                if (f.ends) out.byte('$');
                out.byte('\n');
                f.bol = true;
                continue;
            }
            if (f.bol) {
                f.blank_prev = false;
                if (f.number or f.nonblank) f.numberLine(out);
                f.bol = false;
            }
            if (c == '\t' and f.tabs) {
                out.write("^I");
            } else if (f.nonprinting and c != '\t') {
                // -v: control characters as ^X (DEL as ^?), bytes with the high bit as M- followed by the low 7 bits' notation
                var b = c;
                if (b >= 128) {
                    out.write("M-");
                    b -= 128;
                }
                if (b < 32) {
                    out.byte('^');
                    out.byte(b + 64);
                } else if (b == 127) {
                    out.write("^?");
                } else out.byte(b);
            } else out.byte(c);
        }
    }

    fn numberLine(f: *Fmt, out: *io.Out) void {
        f.line_no += 1;
        out.print("{d: >6}\t", .{f.line_no});
    }
};

pub fn run(ctx: *zu.Ctx) u8 {
    var fmt: Fmt = .{};
    var files: std.ArrayList(cli.Arg) = .empty;
    var p: cli.Parser = .{ .tool = ctx.tool, .specs = &specs, .args = ctx.args };
    while (p.next() catch return 1) |ev| switch (ev) {
        .operand => |a| files.append(ctx.arena, a) catch return 1,
        .opt => |o| switch (specs[o.idx].short) {
            'n' => fmt.number = true,
            'b' => {
                fmt.number = true;
                fmt.nonblank = true;
            },
            's' => fmt.squeeze = true,
            'E' => fmt.ends = true,
            'T' => fmt.tabs = true,
            'v' => fmt.nonprinting = true,
            'A' => {
                fmt.ends = true;
                fmt.tabs = true;
                fmt.nonprinting = true;
            },
            0 => {
                ctx.out.write("usage: cat [-nbsETA] [FILE]...\nConcatenate FILE(s) to standard output.\n");
                return 0;
            },
            else => {},
        },
    };
    if (files.items.len == 0) files.append(ctx.arena, "-") catch return 1;

    var status: u8 = 0;
    for (files.items) |name| {
        var in = io.openOperand(ctx.tool, name) orelse {
            status = 1;
            continue;
        };
        defer io.closeInput(in);
        while (true) {
            const more = in.fill() catch {
                io.readError(ctx.tool, name);
                status = 1;
                break;
            };
            if (!more) break;
            const c = in.chunk();
            if (fmt.plain()) ctx.out.write(c) else fmt.feed(ctx.out, c);
            in.consume(c.len);
        }
    }
    return status;
}
