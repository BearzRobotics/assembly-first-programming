//! uniq [-c] [-d] [-u] [-i] [INPUT]: report or filter repeated ADJACENT lines (sort first to bring equal lines together).
//! -c prefixes each line with its count in a 7-column field; -d prints one copy of each repeated line; -u prints the lines
//! that were not repeated; -i ignores case.
const std = @import("std");
const zu = @import("zu.zig");
const cli = zu.cli;
const io = zu.io;
const sys = zu.sys;

const specs = [_]cli.Spec{
    .{ .short = 'c', .long = "count" },
    .{ .short = 'd', .long = "repeated" },
    .{ .short = 'u', .long = "unique" },
    .{ .short = 'i', .long = "ignore-case" },
    .{ .long = "help" },
};

pub fn run(ctx: *zu.Ctx) u8 {
    var count = false;
    var only_dup = false;
    var only_uniq = false;
    var fold = false;
    var files: std.ArrayList(cli.Arg) = .empty;
    var p: cli.Parser = .{ .tool = ctx.tool, .specs = &specs, .args = ctx.args };
    while (p.next() catch return 1) |ev| switch (ev) {
        .operand => |a| files.append(ctx.arena, a) catch return 1,
        .opt => |o| switch (o.idx) {
            0 => count = true,
            1 => only_dup = true,
            2 => only_uniq = true,
            3 => fold = true,
            else => {
                ctx.out.write("usage: uniq [-cdui] [INPUT]\nFilter adjacent matching lines.\n");
                return 0;
            },
        },
    };
    if (files.items.len > 2) {
        sys.eprint("uniq: extra operand '{s}'\nTry 'uniq --help' for more information.\n", .{files.items[2]});
        return 1;
    }
    if (files.items.len == 2) { // the second operand is an OUTPUT file, not a second input
        const rc = sys.openWrite(files.items[1]);
        if (sys.errno(rc) != .SUCCESS) {
            sys.eprint("uniq: {s}: {s}\n", .{ files.items[1], sys.strerror(sys.errno(rc)) });
            return 1;
        }
        ctx.out.fd = @intCast(rc);
    }
    const name: cli.Arg = if (files.items.len == 1) files.items[0] else "-";
    var in = io.openOperand(ctx.tool, name) orelse return 1;
    defer io.closeInput(in);

    var prev: std.ArrayList(u8) = .empty;
    var cur: std.ArrayList(u8) = .empty;
    var have_prev = false;
    var n: u64 = 0;
    var has_nl = false;
    while (true) {
        const got = in.readLine(ctx.gpa, &cur, &has_nl) catch {
            io.readError(ctx.tool, name);
            return 1;
        };
        if (!got) break;
        if (have_prev and same(prev.items, cur.items, fold)) {
            n += 1;
            continue;
        }
        if (have_prev) emit(ctx.out, prev.items, n, count, only_dup, only_uniq);
        std.mem.swap(std.ArrayList(u8), &prev, &cur);
        have_prev = true;
        n = 1;
    }
    if (have_prev) emit(ctx.out, prev.items, n, count, only_dup, only_uniq);
    return 0;
}

fn same(a: []const u8, b: []const u8, fold: bool) bool {
    if (!fold) return std.mem.eql(u8, a, b);
    return std.ascii.eqlIgnoreCase(a, b);
}

fn emit(out: *io.Out, line: []const u8, n: u64, count: bool, only_dup: bool, only_uniq: bool) void {
    if (only_dup and n < 2) return;
    if (only_uniq and n != 1) return;
    if (count) out.print("{d: >7} ", .{n});
    out.write(line);
    out.byte('\n');
}
