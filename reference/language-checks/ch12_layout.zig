const std = @import("std");
const Careless = struct { a: u8, b: u32, c: u8, d: u32 };           // Zig's default struct layout
const CarelessX = extern struct { a: u8, b: u32, c: u8, d: u32 };   // C-compatible layout
const Character = extern struct {
    xp: u32, hp_max: u16, hp_cur: u16, name_len: u8, name: [32]u8, class_id: u8, level: u8, scores: [6]u8,
};
pub fn main() void {
    std.debug.print("Zig struct         Careless : size {}\n", .{@sizeOf(Careless)});
    std.debug.print("Zig extern struct  CarelessX: size {}, offsets a={} b={} c={} d={}\n", .{ @sizeOf(CarelessX), @offsetOf(CarelessX, "a"), @offsetOf(CarelessX, "b"), @offsetOf(CarelessX, "c"), @offsetOf(CarelessX, "d") });
    std.debug.print("Zig extern struct  Character: size {}, offsets xp={} hp_max={} hp_cur={} name_len={} name={} class_id={} level={} scores={}\n", .{ @sizeOf(Character), @offsetOf(Character, "xp"), @offsetOf(Character, "hp_max"), @offsetOf(Character, "hp_cur"), @offsetOf(Character, "name_len"), @offsetOf(Character, "name"), @offsetOf(Character, "class_id"), @offsetOf(Character, "level"), @offsetOf(Character, "scores") });
}
