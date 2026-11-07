//! Chapter 18: Zig doc comments: `//!` documents the file, `///` the declaration that follows.

/// Return `balance + amount`. Overflow is detected in Debug builds.
pub fn deposit(balance: u32, amount: u32) u32 {
    return balance + amount;
}

test "deposit" {
    try @import("std").testing.expectEqual(@as(u32, 110), deposit(100, 10));
}
