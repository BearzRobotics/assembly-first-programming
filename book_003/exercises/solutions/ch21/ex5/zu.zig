//! zu: one program, many utilities (cat head tail wc cut tr uniq sort grep seq basename true false).
//! `zu TOOL ARGS...` runs a tool; so does a program whose own name is that tool's name (a symlink: `ln -s zu cat`).
//! Zig 0.17.1. The rules every tool follows: results on standard output, diagnostics on standard error as `tool: file: reason`,
//! exit status 0 (success), 1 (a failure the user can name) or 2 (usage error in sort and grep), and a broken pipe ends the
//! program by SIGPIPE as it ends `cat`.
const std = @import("std");
pub const config = @import("config");
pub const sys = @import("sys.zig");
pub const cli = @import("cli.zig");
pub const io = @import("io.zig");

pub const Ctx = struct {
    tool: []const u8,
    gpa: std.mem.Allocator,
    arena: std.mem.Allocator,
    args: []const cli.Arg, // the arguments after the tool name
    env: [:null]const ?[*:0]const u8,
    out: *io.Out,
};

const tools = .{
    .{ "cat", @import("cat.zig") },
    .{ "head", @import("head.zig") },
    .{ "tail", @import("tail.zig") },
    .{ "wc", @import("wc.zig") },
    .{ "cut", @import("cut.zig") },
    .{ "tr", @import("tr.zig") },
    .{ "uniq", @import("uniq.zig") },
    .{ "sort", @import("sort.zig") },
    .{ "grep", @import("grep.zig") },
    .{ "seq", @import("seq.zig") },
    .{ "basename", @import("basename.zig") },
    .{ "true", @import("truefalse.zig").yes },
    .{ "false", @import("truefalse.zig").no },
};

fn baseName(path: []const u8) []const u8 {
    return if (std.mem.lastIndexOfScalar(u8, path, '/')) |i| path[i + 1 ..] else path;
}

fn isTool(name: []const u8) bool {
    inline for (tools) |t| if (std.mem.eql(u8, t[0], name)) return true;
    return false;
}

fn dispatch(ctx: *Ctx) u8 {
    inline for (tools) |t| if (std.mem.eql(u8, t[0], ctx.tool)) return t[1].run(ctx);
    unreachable;
}

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    const argv = try init.minimal.args.toSlice(arena);
    // (exercise 21.5: the line `sys.defaultSigpipe();` is removed here)
    var name: []const u8 = baseName(argv[0]);
    var rest: []const cli.Arg = argv[1..];
    if (!isTool(name)) {
        if (rest.len == 0 or !isTool(rest[0])) {
            sys.eprint("usage: zu TOOL [ARGS...]   (tools: cat head tail wc cut tr uniq sort grep seq basename true false)\n", .{});
            sys.exit(2);
        }
        name = rest[0];
        rest = rest[1..];
    }
    var out: io.Out = .{ .tool = name };
    var ctx: Ctx = .{
        .tool = name,
        .gpa = init.gpa,
        .arena = arena,
        .args = rest,
        .env = init.minimal.environ.block.slice,
        .out = &out,
    };
    const status = dispatch(&ctx);
    out.flush();
    sys.exit(status);
}

test {
    _ = cli;
    inline for (tools) |t| _ = t[1];
}
