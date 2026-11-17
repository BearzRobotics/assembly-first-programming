//! The chapter's allocators as one module.
pub const freelist = @import("freelist.zig");
pub const arena = @import("arena.zig");
pub const pool = @import("pool.zig");
pub const locked = @import("locked.zig");
pub const torture = @import("torture.zig");

test {
    _ = freelist;
    _ = arena;
    _ = pool;
    _ = locked;
    _ = @import("tests.zig");
}
