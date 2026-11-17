//! The library root: everything the executable and other projects may use. Add a file under src/lib/ and re-export it here.
pub const sys = @import("lib/sys.zig");
pub const args = @import("lib/args.zig");

test {
    // pulls in the tests of every file above
    @import("std").testing.refAllDecls(@This());
}
