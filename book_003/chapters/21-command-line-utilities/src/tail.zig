//! tail [-n N | -n +N | -c N | -c +N] [-qv] [FILE...]: the last N lines (default 10) or bytes; `+N` means "starting at item N".
//! It keeps only what it may have to print: N lines (or N bytes) in a ring, never the whole file. (No -f: see exercise 21.6.)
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

pub fn run(ctx: *zu.Ctx) u8 {
    var args = ctx.args;
    var obsolete: [2]cli.Arg = undefined;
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
                    sys.eprint("tail: invalid number of {s}: '{s}'\n", .{ if (bytes) "bytes" else "lines", o.arg });
                    return 1;
                };
            },
            2, 3 => quiet = true,
            4 => verbose = true,
            else => {
                ctx.out.write("usage: tail [-n N | -c N] [-qv] [FILE]...\nPrint the last 10 lines of each FILE.\n");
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
        const ok = if (count.sign == .plus)
            fromItem(ctx, &in, count.n, bytes)
        else if (bytes) lastBytes(ctx, &in, count.n) else lastLines(ctx, &in, count.n);
        if (!ok) {
            io.readError(ctx.tool, name);
            status = 1;
        }
    }
    return status;
}

/// +N: skip the first N-1 lines (bytes), print the rest as it streams.
fn fromItem(ctx: *zu.Ctx, in: *io.Input, n: u64, bytes: bool) bool {
    var skip: u64 = if (n == 0) 0 else n - 1;
    while (in.fill() catch return false) {
        var c = in.chunk();
        if (skip > 0) {
            if (bytes) {
                const t: usize = @intCast(@min(skip, c.len));
                skip -= t;
                c = c[t..];
            } else {
                while (skip > 0) {
                    const nl = std.mem.indexOfScalar(u8, c, '\n') orelse {
                        c = c[c.len..];
                        break;
                    };
                    c = c[nl + 1 ..];
                    skip -= 1;
                }
            }
        }
        ctx.out.write(c);
        in.consume(in.chunk().len);
    }
    return true;
}

fn lastBytes(ctx: *zu.Ctx, in: *io.Input, n: u64) bool {
    const keep: usize = @intCast(@min(n, std.math.maxInt(usize) / 2));
    if (keep == 0) {
        while (in.fill() catch return false) in.consume(in.chunk().len);
        return true;
    }
    var ring: std.ArrayList(u8) = .empty;
    while (in.fill() catch return false) {
        const c = in.chunk();
        ring.appendSlice(ctx.gpa, c) catch return false;
        in.consume(c.len);
        if (ring.items.len > keep) {
            const drop = ring.items.len - keep;
            std.mem.copyForwards(u8, ring.items[0..keep], ring.items[drop..]);
            ring.shrinkRetainingCapacity(keep);
        }
    }
    ctx.out.write(ring.items);
    return true;
}

const Line = struct { text: []u8, nl: bool };

fn lastLines(ctx: *zu.Ctx, in: *io.Input, n: u64) bool {
    var ring: std.ArrayList(Line) = .empty; // grows up to n entries, then rotates
    var next: usize = 0; // index of the oldest entry once the ring is full
    var cur: std.ArrayList(u8) = .empty;
    var nl: bool = false;
    while (in.readLine(ctx.gpa, &cur, &nl) catch return false) {
        if (n == 0) continue;
        const text = ctx.gpa.dupe(u8, cur.items) catch return false;
        if (ring.items.len < n) {
            ring.append(ctx.gpa, .{ .text = text, .nl = nl }) catch return false;
        } else {
            ctx.gpa.free(ring.items[next].text);
            ring.items[next] = .{ .text = text, .nl = nl };
            next = (next + 1) % ring.items.len;
        }
    }
    var i: usize = 0;
    while (i < ring.items.len) : (i += 1) {
        const l = ring.items[(next + i) % ring.items.len];
        ctx.out.write(l.text);
        if (l.nl) ctx.out.byte('\n');
    }
    return true;
}
