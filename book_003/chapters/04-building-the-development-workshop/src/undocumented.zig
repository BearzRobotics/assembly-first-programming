//! A module with two public declarations and only one comment: doccheck.py reports the other one.

/// Documented.
pub fn clamp(v: i32, lo: i32, hi: i32) i32 {
    return @max(lo, @min(v, hi));
}

pub fn forgotten() void {}
