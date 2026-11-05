const std = @import("std");
pub fn main() !void {
    const s = "naïve café €5";
    const cps = try std.unicode.utf8CountCodepoints(s);
    std.debug.print("Zig s.len       = {} bytes;  utf8CountCodepoints = {}\n", .{ s.len, cps });
}
