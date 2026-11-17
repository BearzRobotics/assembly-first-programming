//! tally counts the lines, words and bytes of a byte string, the way `wc` does.
//!
//! The library has no allocator and no I/O: it works on slices you already hold, so it can be used from a
//! utility, a service or freestanding code. Version 1.1.1; the rules for changing it are in `docs/compat.md`.
const std = @import("std");

/// The library's version, `MAJOR.MINOR.PATCH` (semantic versioning; see `docs/compat.md`).
pub const version = "1.1.1";

/// What `count` found. All fields start at zero, so `Counts{}` is the count of the empty string.
pub const Counts = struct {
    /// Newline bytes (`\n`). A final line with no newline is not counted, as in `wc -l`.
    lines: u64 = 0,
    /// Maximal runs of bytes that are not ASCII white space (space, `\t`, `\n`, `\r`, `\x0b`, `\x0c`).
    words: u64 = 0,
    /// Every byte.
    bytes: u64 = 0,
    /// Length in bytes of the longest line, not counting its newline. Added in 1.1.0.
    max_line: u64 = 0,
};

/// Whether `c` is white space for the purpose of splitting words.
pub fn isSpace(c: u8) bool {
    return switch (c) {
        ' ', '\t', '\n', '\r', 0x0b, 0x0c => true,
        else => false,
    };
}

/// Count `data`. The result for a string is the same however it is split and recombined with `add`, provided the cut
/// does not fall inside a word (a cut inside a word counts the word twice: use `Counter` for streams).
pub fn count(data: []const u8) Counts {
    var c: Counts = .{};
    var in_word = false;
    var line: u64 = 0;
    for (data) |b| {
        c.bytes += 1;
        if (b == '\n') {
            c.lines += 1;
            c.max_line = @max(c.max_line, line);
            line = 0;
        } else line += 1;
        const space = isSpace(b);
        if (!space and !in_word) c.words += 1;
        in_word = !space;
    }
    c.max_line = @max(c.max_line, line);
    return c;
}

/// Add `part` to `total`: sums for the three counters, the larger for `max_line`.
pub fn add(part: Counts, total: *Counts) void {
    total.lines += part.lines;
    total.words += part.words;
    total.bytes += part.bytes;
    total.max_line = @max(total.max_line, part.max_line);
}

/// Add up a list of counts; the result of `add` applied to each part in turn, starting from `Counts{}`.
pub fn total_of(parts: []const Counts) Counts {
    var t: Counts = .{};
    for (parts) |p| add(p, &t);
    return t;
}

/// Counts a stream delivered in pieces of any size. Feed the pieces in order with `feed`, then read `total`.
pub const Counter = struct {
    /// The counts so far. `max_line` is final only after `finish`.
    total: Counts = .{},
    /// Internal state (Zig has no private fields): whether the last byte fed was part of a word. Do not touch.
    in_word: bool = false,
    /// Internal state: bytes of the current line so far. Do not touch.
    line: u64 = 0,

    /// Count the next piece of the stream.
    pub fn feed(self: *Counter, piece: []const u8) void {
        for (piece) |b| {
            self.total.bytes += 1;
            if (b == '\n') {
                self.total.lines += 1;
                self.total.max_line = @max(self.total.max_line, self.line);
                self.line = 0;
            } else self.line += 1;
            const space = isSpace(b);
            if (!space and !self.in_word) self.total.words += 1;
            self.in_word = !space;
        }
    }

    /// Close the last line (one with no newline) and return the final counts.
    pub fn finish(self: *Counter) Counts {
        self.total.max_line = @max(self.total.max_line, self.line);
        return self.total;
    }
};

/// What `parseConfig` accepts. See `docs/config.md` for the user's view.
pub const Config = struct {
    /// `mode`: which counters the command line tool prints when no `-l`, `-w` or `-c` is given.
    mode: Mode = .all,
    /// `max_line_warn`: warn on standard error when a line is longer than this many bytes; 0 turns the warning off.
    max_line_warn: u64 = 0,
};

/// Which counters the tool prints.
pub const Mode = enum { all, lines, words, bytes };

/// The ways `parseConfig` can fail.
pub const ConfigError = error{ UnknownKey, BadValue, MissingEquals };

/// Parse the text of a configuration file: `key = value` lines, `#` starts a comment, blank lines are ignored.
/// The first problem is returned; `line_no` (when not null) receives its 1-based line number.
pub fn parseConfig(text: []const u8, line_no: ?*usize) ConfigError!Config {
    var cfg: Config = .{};
    var n: usize = 0;
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        n += 1;
        errdefer if (line_no) |p| {
            p.* = n;
        };
        var line = raw;
        if (std.mem.indexOfScalar(u8, line, '#')) |i| line = line[0..i];
        line = std.mem.trim(u8, line, " \t\r");
        if (line.len == 0) continue;
        const eq = std.mem.indexOfScalar(u8, line, '=') orelse return error.MissingEquals;
        const key = std.mem.trim(u8, line[0..eq], " \t");
        const val = std.mem.trim(u8, line[eq + 1 ..], " \t");
        if (std.mem.eql(u8, key, "mode")) {
            cfg.mode = std.meta.stringToEnum(Mode, val) orelse return error.BadValue;
        } else if (std.mem.eql(u8, key, "max_line_warn")) {
            cfg.max_line_warn = std.fmt.parseInt(u64, val, 10) catch return error.BadValue;
        } else return error.UnknownKey;
    }
    return cfg;
}

test "count: the empty string and a plain line" {
    try std.testing.expectEqual(Counts{}, count(""));
    const c = count("hello world\n");
    try std.testing.expectEqual(@as(u64, 1), c.lines);
    try std.testing.expectEqual(@as(u64, 2), c.words);
    try std.testing.expectEqual(@as(u64, 12), c.bytes);
    try std.testing.expectEqual(@as(u64, 11), c.max_line);
}

test "count: a last line without a newline" {
    const c = count("a b\nlast");
    try std.testing.expectEqual(@as(u64, 1), c.lines);
    try std.testing.expectEqual(@as(u64, 3), c.words);
    try std.testing.expectEqual(@as(u64, 4), c.max_line);
}

test "Counter gives the same answer as count however the stream is cut" {
    const text = "one two  three\n\nfour\tfive six\nseven";
    const whole = count(text);
    var cut: usize = 0;
    while (cut <= text.len) : (cut += 1) {
        var ctr: Counter = .{};
        ctr.feed(text[0..cut]);
        ctr.feed(text[cut..]);
        try std.testing.expectEqual(whole, ctr.finish());
    }
}

test "parseConfig" {
    const cfg = try parseConfig("# comment\nmode = words\nmax_line_warn=80 # trailing\n", null);
    try std.testing.expectEqual(Mode.words, cfg.mode);
    try std.testing.expectEqual(@as(u64, 80), cfg.max_line_warn);
    var at: usize = 0;
    try std.testing.expectError(error.UnknownKey, parseConfig("mode = all\nbogus = 1\n", &at));
    try std.testing.expectEqual(@as(usize, 2), at);
    try std.testing.expectError(error.BadValue, parseConfig("mode = sideways\n", null));
    try std.testing.expectError(error.MissingEquals, parseConfig("mode\n", null));
}
