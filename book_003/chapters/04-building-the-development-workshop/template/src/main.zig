//! @NAME@: the entry point. Keep it thin: parse arguments, call the library, report errors.
const std = @import("std");
const lib = @import("@NAME@_lib");

pub fn main(init: std.process.Init) !void {
    const args = try lib.args.collect(init.gpa, init.minimal.args);
    defer init.gpa.free(args);
    var buf: [128]u8 = undefined;
    const msg = try std.fmt.bufPrint(&buf, "@NAME@: {d} argument(s)\n", .{args.len});
    try lib.sys.writeAll(1, msg);
}
