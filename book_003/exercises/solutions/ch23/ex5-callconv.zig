//! ex5-callconv.zig - exercise 5: a structure of one integer and one floating-point value.
pub const Mixed = extern struct { n: u64, x: f64 };

export fn make_mixed(a: u64, x: f64) callconv(.c) Mixed {
    return .{ .n = a +% 1, .x = x * 2.0 };
}
