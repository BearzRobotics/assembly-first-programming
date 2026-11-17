//! tally counts the lines, words and bytes of a byte string, the way `wc` does. (Version 1.0.0.)
const std = @import("std");

/// The library's version, `MAJOR.MINOR.PATCH`.
pub const version = "1.0.0";

/// What `count` found.
pub const Counts = struct {
    /// Newline bytes.
    lines: u64 = 0,
    /// Words.
    words: u64 = 0,
    /// Every byte.
    bytes: u64 = 0,
};

/// Whether `c` is white space for the purpose of splitting words.
pub fn isSpace(c: u8) bool {
    return switch (c) {
        ' ', '\t', '\n', '\r', 0x0b, 0x0c => true,
        else => false,
    };
}

/// Count `data`.
pub fn count(data: []const u8) Counts {
    var c: Counts = .{};
    var in_word = false;
    for (data) |b| {
        c.bytes += 1;
        if (b == '\n') c.lines += 1;
        const space = isSpace(b);
        if (!space and !in_word) c.words += 1;
        in_word = !space;
    }
    return c;
}

/// Add `part` to `total`.
pub fn add(total: *Counts, part: Counts) void {
    total.lines += part.lines;
    total.words += part.words;
    total.bytes += part.bytes;
}

pub fn total_of(parts: []const Counts) Counts {
    var t: Counts = .{};
    for (parts) |p| add(&t, p);
    return t;
}
