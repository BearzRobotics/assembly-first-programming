// Chapter 31: the same record in Zig. `extern struct` has C's layout; a plain `struct` has no promised layout.
const std = @import("std");
const Character = extern struct { xp: u32, hp_max: u16, hp_cur: u16, name_len: u8, name: [32]u8, class_id: u8, level: u8, scores: [6]u8 };
const Plain = struct { xp: u32, hp_max: u16, hp_cur: u16, name_len: u8, name: [32]u8, class_id: u8, level: u8, scores: [6]u8 };
pub fn main() void {
    std.debug.print("Zig  size {d}: xp {d} hp_max {d} hp_cur {d} name_len {d} name {d} class_id {d} level {d} scores {d}\n", .{ @sizeOf(Character), @offsetOf(Character, "xp"), @offsetOf(Character, "hp_max"), @offsetOf(Character, "hp_cur"), @offsetOf(Character, "name_len"), @offsetOf(Character, "name"), @offsetOf(Character, "class_id"), @offsetOf(Character, "level"), @offsetOf(Character, "scores") });
    std.debug.print("Zig plain struct: size {d} (no layout promise; the compiler may reorder)\n", .{@sizeOf(Plain)});
}
