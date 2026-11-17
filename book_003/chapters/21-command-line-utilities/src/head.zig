//! head [-n N | -c N] [-qv] [FILE...]: the first N lines (default 10) or bytes. A negative count (-n -3) means "all but the last 3".
//! It stops reading as soon as it has what it needs, so `yes | head -n 3` ends.
const std = @import("std");
const zu = @import("zu.zig");
const cli = zu.cli;
const io = zu.io;
const sys = zu.sys;

const specs = [_]cli.Spec{
    .{ .short = 'n', .long = "lines", .arg = true },
    .{ .short = 'c', .long = "bytes", .arg = true },
    .{ .short = 'q', .long = "quiet" },
    .{ .long = "silent" },
    .{ .short = 'v', .long = "verbose" },
    .{ .long = "help" },
};

const Line = struct { text: []u8, nl: bool };

pub fn run(ctx: *zu.Ctx) u8 {
    var args = ctx.args;
    var obsolete: [2]cli.Arg = undefined;
    // `head -5` is the old spelling of `head -n 5` (only as the first argument)
    if (args.len > 0 and args[0].len > 1 and args[0][0] == '-' and cli.parseCount(args[0][1..]) != null) {
        obsolete = .{ "-n", args[0][1..] };
        const joined = ctx.arena.alloc(cli.Arg, args.len + 1) catch return 1;
        joined[0] = obsolete[0];
        joined[1] = obsolete[1];
        @memcpy(joined[2..], args[1..]);
        args = joined;
    }
    var count: io.Count = .{ .n = 10, .sign = .none };
    var bytes = false;
    var quiet = false;
    var verbose = false;
    var files: std.ArrayList(cli.Arg) = .empty;
    var p: cli.Parser = .{ .tool = ctx.tool, .specs = &specs, .args = args };
    while (p.next() catch return 1) |ev| switch (ev) {
        .operand => |a| files.append(ctx.arena, a) catch return 1,
        .opt => |o| switch (o.idx) {
            0, 1 => {
                bytes = o.idx == 1;
                count = io.Count.parse(o.arg) orelse {
                    sys.eprint("head: invalid number of {s}: '{s}'\n", .{ if (bytes) "bytes" else "lines", o.arg });
                    return 1;
                };
            },
            2, 3 => quiet = true,
            4 => verbose = true,
            else => {
                ctx.out.write("usage: head [-n N | -c N] [-qv] [FILE]...\nPrint the first 10 lines of each FILE.\n");
                return 0;
            },
        },
    };
    if (files.items.len == 0) files.append(ctx.arena, "-") catch return 1;
    const headers = verbose or (files.items.len > 1 and !quiet);

    var status: u8 = 0;
    var first = true;
    for (files.items) |name| {
        var in = io.openOperand(ctx.tool, name) orelse {
            status = 1;
            continue;
        };
        defer io.closeInput(in);
        if (headers) io.header(ctx.out, name, &first);
        const ok = if (bytes) headBytes(ctx, &in, count) else headLines(ctx, &in, count);
        if (!ok) {
            io.readError(ctx.tool, name);
            status = 1;
        }
    }
    return status;
}

fn headLines(ctx: *zu.Ctx, in: *io.Input, count: io.Count) bool {
    if (count.sign != .minus) {
        var remaining = count.n;
        if (zu.config.bug.len > 0 and std.mem.eql(u8, zu.config.bug, "head_off_by_one")) remaining += 1;
        while (remaining > 0) {
            if (!(in.fill() catch return false)) return true;
            const c = in.chunk();
            if (std.mem.indexOfScalar(u8, c, '\n')) |nl| {
                ctx.out.write(c[0 .. nl + 1]);
                in.consume(nl + 1);
                remaining -= 1;
            } else {
                ctx.out.write(c);
                in.consume(c.len);
            }
        }
        return true;
    }
    // all but the last N lines: hold N lines back
    var queue: std.ArrayList(Line) = .empty;
    var start: usize = 0;
    var cur: std.ArrayList(u8) = .empty;
    var nl: bool = false;
    while (in.readLine(ctx.gpa, &cur, &nl) catch return false) {
        const text = ctx.gpa.dupe(u8, cur.items) catch return false;
        queue.append(ctx.gpa, .{ .text = text, .nl = nl }) catch return false;
        while (queue.items.len - start > count.n) {
            const l = queue.items[start];
            start += 1;
            ctx.out.write(l.text);
            if (l.nl) ctx.out.byte('\n');
            ctx.gpa.free(l.text);
        }
    }
    return true;
}

fn headBytes(ctx: *zu.Ctx, in: *io.Input, count: io.Count) bool {
    if (count.sign != .minus) {
        var remaining = count.n;
        while (remaining > 0) {
            if (!(in.fill() catch return false)) return true;
            const c = in.chunk();
            const take: usize = @intCast(@min(remaining, c.len));
            ctx.out.write(c[0..take]);
            in.consume(take);
            remaining -= take;
        }
        return true;
    }
    var pending: std.ArrayList(u8) = .empty;
    const keep: usize = @intCast(@min(count.n, std.math.maxInt(usize) / 2));
    while (in.fill() catch return false) {
        const c = in.chunk();
        pending.appendSlice(ctx.gpa, c) catch return false;
        in.consume(c.len);
        if (pending.items.len > keep) {
            const emit = pending.items.len - keep;
            ctx.out.write(pending.items[0..emit]);
            std.mem.copyForwards(u8, pending.items[0..keep], pending.items[emit..]);
            pending.shrinkRetainingCapacity(keep);
        }
    }
    return true;
}
