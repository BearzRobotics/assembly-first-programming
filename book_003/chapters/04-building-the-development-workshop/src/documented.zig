//! A module whose every public declaration is documented: doccheck.py accepts it.

/// The largest of two values.
pub fn max(a: u32, b: u32) u32 {
    return if (a > b) a else b;
}

/// A point in the plane.
pub const Point = struct { x: i32, y: i32 };

fn helper() void {} // not public: no comment needed
