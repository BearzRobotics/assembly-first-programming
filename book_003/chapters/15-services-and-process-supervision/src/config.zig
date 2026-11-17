//! The supervisor's configuration file.
//!
//!     # comment
//!     [service web]
//!     command         = /usr/bin/python3 -m http.server 8080
//!     restart         = on-failure        # no | on-failure | always
//!     max_restarts    = 3                 # at most this many restarts ...
//!     window_ms       = 10000             # ... within this many milliseconds, else the service is "failed"
//!     backoff_ms      = 100               # wait before the first restart, doubled after each consecutive failure
//!     backoff_max_ms  = 2000
//!     stable_ms       = 1000              # a run this long counts as healthy: the backoff starts over
//!     stop_timeout_ms = 1000              # after SIGTERM, wait this long, then SIGKILL
//!
//! A line is blank, a comment (first non-blank character `#`), a section header or `key = value`. There is no quoting in
//! `command`: arguments are separated by blanks. Parsing is a pure function: text in, specs (or the first error with its
//! line number) out, so it can be tested without any process.
const std = @import("std");

pub const Policy = enum { no, on_failure, always };

pub const max_args = 16;

pub const Spec = struct {
    name: []const u8,
    command: []const u8,
    restart: Policy = .on_failure,
    max_restarts: u32 = 3,
    window_ms: u32 = 10_000,
    backoff_ms: u32 = 100,
    backoff_max_ms: u32 = 2_000,
    stable_ms: u32 = 1_000,
    stop_timeout_ms: u32 = 1_000,

    /// True if a running service with the old spec must be restarted to match the new one.
    pub fn needsRestart(old: Spec, new: Spec) bool {
        return !std.mem.eql(u8, old.command, new.command);
    }
};

pub const ParseError = struct {
    line: usize,
    what: []const u8,
};

pub const Result = union(enum) {
    ok: []Spec,
    err: ParseError,
};

fn fail(line: usize, what: []const u8) Result {
    return .{ .err = .{ .line = line, .what = what } };
}

/// Parse `text`. The returned specs (and their strings) are allocated from `a`; the caller frees them with the arena.
pub fn parse(a: std.mem.Allocator, text: []const u8) !Result {
    var specs: std.ArrayList(Spec) = .empty;
    var cur: ?Spec = null;
    var cur_line: usize = 0; // the line of the current service's header
    var lines = std.mem.splitScalar(u8, text, '\n');
    var n: usize = 0;
    while (lines.next()) |raw| {
        n += 1;
        const line = std.mem.trim(u8, raw, " \t\r");
        if (line.len == 0 or line[0] == '#') continue;
        if (line[0] == '[') {
            if (line[line.len - 1] != ']') return fail(n, "section header without ']'");
            const inner = std.mem.trim(u8, line[1 .. line.len - 1], " \t");
            if (!std.mem.startsWith(u8, inner, "service ")) return fail(n, "only [service NAME] sections exist");
            const name = std.mem.trim(u8, inner["service ".len..], " \t");
            if (name.len == 0 or name.len > 32) return fail(n, "service name must be 1 to 32 characters");
            for (name) |c| if (!(std.ascii.isAlphanumeric(c) or c == '-' or c == '_')) return fail(n, "service name: letters, digits, - and _ only");
            for (specs.items) |s| if (std.mem.eql(u8, s.name, name)) return fail(n, "duplicate service name");
            if (cur) |c| if (std.mem.eql(u8, c.name, name)) return fail(n, "duplicate service name");
            if (cur) |c| {
                if (c.command.len == 0) return fail(cur_line, "service has no command");
                try specs.append(a, c);
            }
            cur = .{ .name = try a.dupe(u8, name), .command = "" };
            cur_line = n;
            continue;
        }
        var spec = &(cur orelse return fail(n, "a setting before any [service] section"));
        const eq = std.mem.indexOfScalar(u8, line, '=') orelse return fail(n, "expected key = value");
        const key = std.mem.trim(u8, line[0..eq], " \t");
        var value = std.mem.trim(u8, line[eq + 1 ..], " \t");
        if (std.mem.indexOf(u8, value, " #")) |h| value = std.mem.trim(u8, value[0..h], " \t"); // a trailing comment
        if (std.mem.eql(u8, key, "command")) {
            if (value.len == 0) return fail(n, "empty command");
            var words: usize = 0;
            var it = std.mem.tokenizeAny(u8, value, " \t");
            while (it.next()) |_| words += 1;
            if (words > max_args) return fail(n, "too many arguments in command");
            spec.command = try a.dupe(u8, value);
        } else if (std.mem.eql(u8, key, "restart")) {
            spec.restart = if (std.mem.eql(u8, value, "no")) .no else if (std.mem.eql(u8, value, "on-failure")) .on_failure else if (std.mem.eql(u8, value, "always")) .always else return fail(n, "restart must be no, on-failure or always");
        } else {
            const field = for ([_][]const u8{ "max_restarts", "window_ms", "backoff_ms", "backoff_max_ms", "stable_ms", "stop_timeout_ms" }) |k| {
                if (std.mem.eql(u8, key, k)) break k;
            } else return fail(n, "unknown setting");
            const num = std.fmt.parseInt(u32, value, 10) catch return fail(n, "not a number");
            inline for (.{ "max_restarts", "window_ms", "backoff_ms", "backoff_max_ms", "stable_ms", "stop_timeout_ms" }) |k| {
                if (std.mem.eql(u8, field, k)) @field(spec, k) = num;
            }
        }
    }
    if (cur) |c| {
        if (c.command.len == 0) return fail(cur_line, "service has no command");
        try specs.append(a, c);
    }
    if (specs.items.len == 0) return fail(0, "no services defined"); // line 0: not about any one line
    return .{ .ok = try specs.toOwnedSlice(a) };
}

fn expectErr(text: []const u8, line: usize, what: []const u8) !void {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    switch (try parse(arena.allocator(), text)) {
        .ok => return error.ExpectedAnError,
        .err => |e| {
            try std.testing.expectEqual(line, e.line);
            try std.testing.expectEqualStrings(what, e.what);
        },
    }
}

test "a complete file" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const r = try parse(arena.allocator(),
        \\# two services
        \\[service web]
        \\command = /bin/web --port 80   # trailing comment
        \\restart = always
        \\max_restarts = 5
        \\
        \\[service db]
        \\command = /bin/db
        \\stop_timeout_ms = 250
    );
    const specs = r.ok;
    try std.testing.expectEqual(@as(usize, 2), specs.len);
    try std.testing.expectEqualStrings("web", specs[0].name);
    try std.testing.expectEqualStrings("/bin/web --port 80", specs[0].command);
    try std.testing.expectEqual(Policy.always, specs[0].restart);
    try std.testing.expectEqual(@as(u32, 5), specs[0].max_restarts);
    try std.testing.expectEqual(@as(u32, 250), specs[1].stop_timeout_ms);
    try std.testing.expectEqual(Policy.on_failure, specs[1].restart); // the default
}

test "every kind of error names its line" {
    try expectErr("command = x\n", 1, "a setting before any [service] section");
    try expectErr("[service a]\ncommand = x\n[service a]\ncommand = y\n", 3, "duplicate service name");
    try expectErr("[service a]\nrestart = sometimes\n", 2, "restart must be no, on-failure or always");
    try expectErr("[service a]\ncommand x\n", 2, "expected key = value");
    try expectErr("[service a]\ncommand = x\nmax_restarts = many\n", 3, "not a number");
    try expectErr("[service a]\ncommand = x\ncolour = red\n", 3, "unknown setting");
    try expectErr("[service a]\n[service b]\ncommand = y\n", 1, "service has no command");
    try expectErr("[service a]\ncommand = x\n[service b]\n", 3, "service has no command");
    try expectErr("[service a b]\ncommand = x\n", 1, "service name: letters, digits, - and _ only");
    try expectErr("[daemon a]\n", 1, "only [service NAME] sections exist");
    try expectErr("[service a\n", 1, "section header without ']'");
    try expectErr("# nothing\n", 0, "no services defined");
    try expectErr("[service a]\ncommand = x\nstop_timeout_ms = -5\n", 3, "not a number");
}
