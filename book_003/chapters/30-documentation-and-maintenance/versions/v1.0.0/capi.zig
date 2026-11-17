//! The C interface of libtally 1.0.0.
const tally = @import("tally.zig");

/// The counters, 24 bytes.
pub const TallyCounts = extern struct {
    /// Number of newline bytes.
    lines: u64,
    /// Number of words.
    words: u64,
    /// Number of bytes.
    bytes: u64,
};

/// The library version as a NUL-terminated string.
export fn tally_version() callconv(.c) [*:0]const u8 {
    return tally.version;
}

/// Count `len` bytes at `data` into `out`. Returns 0, or -1 for a null pointer.
export fn tally_count(data: ?[*]const u8, len: usize, out: ?*TallyCounts) callconv(.c) c_int {
    const o = out orelse return -1;
    const d = data orelse return -1;
    const c = tally.count(d[0..len]);
    o.* = .{ .lines = c.lines, .words = c.words, .bytes = c.bytes };
    return 0;
}
