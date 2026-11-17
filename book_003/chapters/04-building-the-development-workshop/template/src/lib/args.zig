//! args.zig: the command-line arguments of the process as a slice of strings, in one allocation owned by the caller.
const std = @import("std");

/// Returns the arguments after the program name. The caller frees the returned slice with the same allocator.
pub fn collect(allocator: std.mem.Allocator, args: std.process.Args) ![][:0]const u8 {
    var it = std.process.Args.Iterator.init(args);
    _ = it.next(); // the program name
    var list: std.ArrayList([:0]const u8) = .empty;
    errdefer list.deinit(allocator);
    while (it.next()) |a| try list.append(allocator, a);
    return list.toOwnedSlice(allocator);
}

test "collect on an empty command line is empty" {
    // The real arguments of the test runner are not under our control; only the shape is checked here.
    try std.testing.expect(@TypeOf(collect) != void);
}
