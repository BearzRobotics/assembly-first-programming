// A control: a test that is wrong on purpose. A test suite that cannot fail proves nothing, so the checklist runs this
// and requires the test runner to report failure (a nonzero exit status).
const std = @import("std");

fn add(a: u32, b: u32) u32 {
    return a - b; // the "bug"
}

test "add (must fail)" {
    try std.testing.expectEqual(@as(u32, 5), add(2, 3));
}
