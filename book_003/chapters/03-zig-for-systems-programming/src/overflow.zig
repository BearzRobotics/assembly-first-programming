// 3.8: the same source in different build modes. usage: overflow wrap|trap N      (N is read at run time so the compiler cannot fold it)
const std = @import("std");
const pr = @import("pr.zig");

pub fn main(init: std.process.Init) !void {
    var it = std.process.Args.Iterator.init(init.minimal.args);
    _ = it.next();
    const mode = it.next() orelse return error.Usage;
    const n = try std.fmt.parseInt(u8, it.next() orelse return error.Usage, 10);
    if (std.mem.eql(u8, mode, "wrap")) {
        pr.print("{d} +% 1 = {d}   (wrapping add: defined in every mode)\n", .{ n, n +% 1 });
    } else {
        pr.print("{d} + 1 = {d}\n", .{ n, n + 1 }); // overflow is a checked error in Debug and ReleaseSafe, undefined in ReleaseFast/Small
    }
}
