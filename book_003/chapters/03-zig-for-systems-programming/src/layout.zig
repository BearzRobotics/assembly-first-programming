// 3.1: types are sizes. @sizeOf, @alignOf and @offsetOf are ordinary compile-time values, so a layout is something you can print and assert.
const std = @import("std");
const pr = @import("pr.zig");

const Auto = struct { a: u8, b: u32, c: u8 }; // Zig may reorder the fields of an ordinary struct
const Extern = extern struct { a: u8, b: u32, c: u8 }; // C layout: fields in order, C padding rules
const Packed = packed struct { a: u3, b: u5, c: u8 }; // bits, no padding, backed by an integer
const Tag = enum(u8) { red, green, blue };
const Shape = union(enum) { circle: f32, rect: struct { w: f32, h: f32 }, none };

fn show(comptime T: type) void {
    pr.print("{s:<22} size {d:>2}  align {d}\n", .{ @typeName(T), @sizeOf(T), @alignOf(T) });
}

pub fn main() void {
    show(u8);
    show(u32);
    show(u64);
    show(usize);
    show(u128);
    show(bool);
    show(void);
    show(u3); // 3 bits of information, stored in a whole byte
    show([4]u16);
    show([]const u8); // a slice: pointer and length
    show(*u8);
    show(?*u8); // an optional pointer uses address 0 for null: no extra space
    show(?u32); // an optional integer needs a flag: twice the size
    show(anyerror!u32);
    show(Tag);
    show(Shape);
    pr.print("\nAuto   size {d}, offsets a={d} b={d} c={d}\n", .{ @sizeOf(Auto), @offsetOf(Auto, "a"), @offsetOf(Auto, "b"), @offsetOf(Auto, "c") });
    pr.print("Extern size {d}, offsets a={d} b={d} c={d}\n", .{ @sizeOf(Extern), @offsetOf(Extern, "a"), @offsetOf(Extern, "b"), @offsetOf(Extern, "c") });
    pr.print("Packed size {d} bytes, {d} bits\n", .{ @sizeOf(Packed), @bitSizeOf(Packed) });
}
