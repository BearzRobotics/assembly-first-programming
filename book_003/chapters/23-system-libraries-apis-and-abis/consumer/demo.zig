const std = @import("std");
const c = @import("c");

fn visit(key: [*c]const u8, value: [*c]const u8, user: ?*anyopaque) callconv(.c) c_int {
    const n: *u32 = @ptrCast(@alignCast(user.?));
    n.* += 1;
    std.debug.print("  {s} = {s}\n", .{ key, value });
    return 0;
}

pub fn main() !void {
    var tab: ?*c.tab_t = null;
    var o = c.tab_options{ .size = @sizeOf(c.tab_options), .alloc = null, .release = null, .max_entries = 0 };
    if (c.tab_open(&o, &tab) != c.TAB_OK) return error.Open;
    defer c.tab_close(tab);
    _ = c.tab_put(tab, "colour", "green");
    _ = c.tab_put(tab, "shape", "round");
    var seen: u32 = 0;
    _ = c.tab_foreach(tab, visit, &seen);
    std.debug.print("visited {d}, count {d}, version {s}\n", .{ seen, c.tab_count(tab), c.tab_version() });
}
