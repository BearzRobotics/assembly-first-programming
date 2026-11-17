//! basename NAME [SUFFIX] | basename -a [-s SUFFIX] NAME...: strip the directory part (and a suffix) from a path.
//! It works on the TEXT of the name and never touches the file system: `basename /no/such/dir/` is `dir`.
const std = @import("std");
const zu = @import("zu.zig");
const cli = zu.cli;
const sys = zu.sys;

const specs = [_]cli.Spec{
    .{ .short = 'a', .long = "multiple" },
    .{ .short = 's', .long = "suffix", .arg = true },
    .{ .long = "help" },
};

/// The last path component, trailing slashes ignored; "/" stays "/"; "" stays "".
pub fn base(name: []const u8) []const u8 {
    if (name.len == 0) return name;
    var end = name.len;
    while (end > 1 and name[end - 1] == '/') end -= 1;
    if (end == 1 and name[0] == '/') return name[0..1];
    const start = if (std.mem.lastIndexOfScalar(u8, name[0..end], '/')) |i| i + 1 else 0;
    return name[start..end];
}

fn stripSuffix(b: []const u8, suffix: []const u8) []const u8 {
    if (suffix.len > 0 and b.len > suffix.len and std.mem.endsWith(u8, b, suffix)) return b[0 .. b.len - suffix.len];
    return b;
}

pub fn run(ctx: *zu.Ctx) u8 {
    var multiple = false;
    var suffix: []const u8 = "";
    var names: std.ArrayList(cli.Arg) = .empty;
    var p: cli.Parser = .{ .tool = ctx.tool, .specs = &specs, .args = ctx.args };
    while (p.next() catch return 1) |ev| switch (ev) {
        .operand => |a| names.append(ctx.arena, a) catch return 1,
        .opt => |o| switch (o.idx) {
            0 => multiple = true,
            1 => {
                suffix = o.arg;
                multiple = true;
            },
            else => {
                ctx.out.write("usage: basename NAME [SUFFIX]\n   or: basename -a [-s SUFFIX] NAME...\n");
                return 0;
            },
        },
    };
    if (names.items.len == 0) {
        sys.eprint("basename: missing operand\nTry 'basename --help' for more information.\n", .{});
        return 1;
    }
    if (!multiple) {
        if (names.items.len > 2) {
            sys.eprint("basename: extra operand '{s}'\nTry 'basename --help' for more information.\n", .{names.items[2]});
            return 1;
        }
        if (names.items.len == 2) suffix = names.items[1];
        names.shrinkRetainingCapacity(1);
    }
    for (names.items) |n| {
        ctx.out.write(stripSuffix(base(n), suffix));
        ctx.out.byte('\n');
    }
    return 0;
}

test "base" {
    try std.testing.expectEqualStrings("c", base("/a/b/c"));
    try std.testing.expectEqualStrings("c", base("a/b/c///"));
    try std.testing.expectEqualStrings("/", base("///"));
    try std.testing.expectEqualStrings("", base(""));
    try std.testing.expectEqualStrings("x", base("x"));
    try std.testing.expectEqualStrings("c", stripSuffix("c.txt", ".txt"));
    try std.testing.expectEqualStrings(".txt", stripSuffix(".txt", ".txt")); // never strips everything
}
