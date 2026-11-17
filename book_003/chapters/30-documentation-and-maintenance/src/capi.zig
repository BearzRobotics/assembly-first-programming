//! The C interface of libtally: what a program written in C, or any language with a C FFI, links against.
//! The Zig API in `tally.zig` may change at a minor version; the symbols and structures here follow the stricter ABI
//! rules in `docs/compat.md`: a structure is never changed once published, new fields get a new structure and function.
const tally = @import("tally.zig");

/// The counters of library version 1.0.0, 24 bytes. Layout is frozen: do not add fields (use `TallyCountsEx`).
pub const TallyCounts = extern struct {
    /// Number of newline bytes.
    lines: u64,
    /// Number of words.
    words: u64,
    /// Number of bytes.
    bytes: u64,
};

/// The counters since version 1.1.0, 32 bytes: `TallyCounts` followed by `max_line`.
pub const TallyCountsEx = extern struct {
    /// Number of newline bytes.
    lines: u64,
    /// Number of words.
    words: u64,
    /// Number of bytes.
    bytes: u64,
    /// Length of the longest line.
    max_line: u64,
};

/// The library version as a NUL-terminated string such as `1.1.0`. The pointer stays valid for the life of the program.
export fn tally_version() callconv(.c) [*:0]const u8 {
    return tally.version;
}

/// Count `len` bytes at `data` into `out` (version 1.0.0 layout). Returns 0, or -1 when `data` or `out` is null.
export fn tally_count(data: ?[*]const u8, len: usize, out: ?*TallyCounts) callconv(.c) c_int {
    const o = out orelse return -1;
    const d = data orelse return -1;
    const c = tally.count(d[0..len]);
    o.* = .{ .lines = c.lines, .words = c.words, .bytes = c.bytes };
    return 0;
}

/// Count `len` bytes at `data` into `out` (version 1.1.0 layout, with `max_line`). Returns 0, or -1 for a null pointer.
export fn tally_count_ex(data: ?[*]const u8, len: usize, out: ?*TallyCountsEx) callconv(.c) c_int {
    const o = out orelse return -1;
    const d = data orelse return -1;
    const c = tally.count(d[0..len]);
    o.* = .{ .lines = c.lines, .words = c.words, .bytes = c.bytes, .max_line = c.max_line };
    return 0;
}
