//! counter.zig: the library file added in exercise 2 (copied into src/lib/ of a new project).

/// A counter that stops at a limit instead of overflowing.
pub const Counter = struct {
    value: u32 = 0,
    limit: u32,

    /// Adds one; returns false (and changes nothing) once the limit is reached.
    pub fn bump(self: *Counter) bool {
        if (self.value >= self.limit) return false;
        self.value += 1;
        return true;
    }
};

test "counter stops at its limit" {
    const std = @import("std");
    var c: Counter = .{ .limit = 2 };
    try std.testing.expect(c.bump());
    try std.testing.expect(c.bump());
    try std.testing.expect(!c.bump());
    try std.testing.expectEqual(@as(u32, 2), c.value);
}
