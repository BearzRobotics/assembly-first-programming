//! Expansion: a raw word -> the strings a command receives. The order is the POSIX order, simplified:
//!   tilde -> parameter, command and arithmetic substitution -> field splitting (unquoted results only) -> pathname expansion
//!   (`*`, `?`, `[...]`) -> quote removal. Quote removal happens as the bytes are collected: each byte remembers whether it was
//!   quoted, because only unquoted `*`, `?` and `[` are glob characters and only unquoted expansion results are split.
const std = @import("std");
const sys = @import("sys.zig");
const shell = @import("shell.zig");
const Shell = shell.Shell;
const Allocator = std.mem.Allocator;
const config = @import("config");

pub const Field = struct { text: []u8, quoted: []bool };

const Builder = struct {
    a: Allocator,
    fields: std.ArrayList(Field) = .empty,
    cur: std.ArrayList(u8) = .empty,
    curq: std.ArrayList(bool) = .empty,
    has: bool = false,
    split_enabled: bool,

    fn lit(b: *Builder, bytes: []const u8, quoted: bool) !void {
        for (bytes) |c| {
            try b.cur.append(b.a, c);
            try b.curq.append(b.a, quoted);
        }
        if (quoted or bytes.len > 0) b.has = true;
    }

    /// An unquoted expansion result: split at white space (the default IFS) into fields.
    fn splitText(b: *Builder, bytes: []const u8) !void {
        if (!b.split_enabled) return b.lit(bytes, true);
        for (bytes) |c| {
            if (c == ' ' or c == '\t' or c == '\n') {
                try b.endField();
            } else {
                try b.cur.append(b.a, c);
                try b.curq.append(b.a, false);
                b.has = true;
            }
        }
    }

    fn endField(b: *Builder) !void {
        if (!b.has) return;
        try b.fields.append(b.a, .{ .text = try b.a.dupe(u8, b.cur.items), .quoted = try b.a.dupe(bool, b.curq.items) });
        b.cur.clearRetainingCapacity();
        b.curq.clearRetainingCapacity();
        b.has = false;
    }
};

pub const Error = error{ OutOfMemory, BadSubstitution };

/// The fields of a word (splitting and pathname expansion on).
pub fn expandFields(sh: *Shell, a: Allocator, raw: []const u8) Error![]const []const u8 {
    var b: Builder = .{ .a = a, .split_enabled = true };
    try expandInto(sh, &b, raw, true);
    try b.endField();
    var out: std.ArrayList([]const u8) = .empty;
    for (b.fields.items) |f| {
        if (hasGlob(f)) {
            if (try glob(a, f)) |matches| {
                for (matches) |m| try out.append(a, m);
                continue;
            }
        }
        try out.append(a, f.text);
    }
    return out.items;
}

/// A word that is not split or globbed (assignment values, redirection targets, `for` is not one of these).
pub fn expandSingle(sh: *Shell, a: Allocator, raw: []const u8) Error![]const u8 {
    var b: Builder = .{ .a = a, .split_enabled = false };
    try expandInto(sh, &b, raw, false);
    return try a.dupe(u8, b.cur.items);
}

fn isNameStart(c: u8) bool {
    return std.ascii.isAlphabetic(c) or c == '_';
}

fn expandInto(sh: *Shell, b: *Builder, w: []const u8, tilde: bool) Error!void {
    var i: usize = 0;
    if (tilde and w.len > 0 and w[0] == '~' and (w.len == 1 or w[1] == '/')) {
        if (sh.getVar("HOME")) |home| {
            try b.lit(home, true);
            i = 1;
        }
    }
    while (i < w.len) {
        const c = w[i];
        switch (c) {
            '\\' => {
                if (i + 1 < w.len and w[i + 1] == '\n') {
                    i += 2; // backslash-newline: a line continuation, removed
                } else if (i + 1 < w.len) {
                    try b.lit(w[i + 1 .. i + 2], true);
                    i += 2;
                } else {
                    try b.lit("\\", true);
                    i += 1;
                }
            },
            '\'' => {
                const e = std.mem.indexOfScalarPos(u8, w, i + 1, '\'') orelse w.len;
                try b.lit(w[i + 1 .. e], true);
                i = e + 1;
            },
            '"' => {
                b.has = true; // "" is an empty field, not no field
                i += 1;
                while (i < w.len and w[i] != '"') {
                    if (w[i] == '\\' and i + 1 < w.len and w[i + 1] == '\n') {
                        i += 2;
                    } else if (w[i] == '\\' and i + 1 < w.len and std.mem.indexOfScalar(u8, "$`\"\\", w[i + 1]) != null) {
                        try b.lit(w[i + 1 .. i + 2], true);
                        i += 2;
                    } else if (w[i] == '$') {
                        try dollar(sh, b, w, &i, true);
                    } else if (w[i] == '`') {
                        try backtick(sh, b, w, &i, true);
                    } else {
                        try b.lit(w[i .. i + 1], true);
                        i += 1;
                    }
                }
                i += 1;
            },
            '$' => try dollar(sh, b, w, &i, false),
            '`' => try backtick(sh, b, w, &i, false),
            else => {
                try b.lit(w[i .. i + 1], false);
                i += 1;
            },
        }
    }
}

fn backtick(sh: *Shell, b: *Builder, w: []const u8, i: *usize, quoted: bool) Error!void {
    var j = i.* + 1;
    var body: std.ArrayList(u8) = .empty;
    while (j < w.len and w[j] != '`') {
        if (w[j] == '\\' and j + 1 < w.len and std.mem.indexOfScalar(u8, "$`\\", w[j + 1]) != null) j += 1;
        try body.append(b.a, w[j]);
        j += 1;
    }
    i.* = j + 1;
    const out = try sh.commandSubstitution(b.a, body.items);
    if (quoted) try b.lit(out, true) else try b.splitText(out);
}

/// Find the `)` that closes a `$(` whose body starts at `start`.
fn matchParen(w: []const u8, start: usize) usize {
    var depth: usize = 1;
    var j = start;
    while (j < w.len) : (j += 1) {
        switch (w[j]) {
            '(' => depth += 1,
            ')' => {
                depth -= 1;
                if (depth == 0) return j;
            },
            '\'' => j = std.mem.indexOfScalarPos(u8, w, j + 1, '\'') orelse w.len,
            '"' => {
                j += 1;
                while (j < w.len and w[j] != '"') : (j += 1) if (w[j] == '\\') {
                    j += 1;
                };
            },
            '\\' => j += 1,
            else => {},
        }
    }
    return w.len;
}

fn emit(b: *Builder, text: []const u8, quoted: bool) Error!void {
    if (quoted) try b.lit(text, true) else try b.splitText(text);
}

fn dollar(sh: *Shell, b: *Builder, w: []const u8, i: *usize, quoted: bool) Error!void {
    const a = b.a;
    const j = i.* + 1;
    if (j >= w.len) {
        try b.lit("$", true);
        i.* = j;
        return;
    }
    const c = w[j];
    if (c == '(') {
        if (j + 1 < w.len and w[j + 1] == '(') { // $(( arithmetic ))
            const end = matchParen(w, j + 2); // the first of the closing ))
            const expr = w[j + 2 .. @min(end, w.len)];
            const text = try expandSingleInner(sh, a, expr);
            const v = shell.arith(sh, text) catch {
                sys.err("zish: arithmetic syntax error: {s}\n", .{text});
                return error.BadSubstitution;
            };
            var buf: [24]u8 = undefined;
            try emit(b, std.fmt.bufPrint(&buf, "{d}", .{v}) catch unreachable, quoted);
            i.* = @min(w.len, end + 2);
            return;
        }
        const end = matchParen(w, j + 1);
        const out = try sh.commandSubstitution(a, w[j + 1 .. @min(end, w.len)]);
        try emit(b, out, quoted);
        i.* = @min(w.len, end + 1);
        return;
    }
    if (c == '{') {
        const end = std.mem.indexOfScalarPos(u8, w, j, '}') orelse w.len;
        const body = w[j + 1 .. @min(end, w.len)];
        i.* = @min(w.len, end + 1);
        try braced(sh, b, body, quoted);
        return;
    }
    if (isNameStart(c)) {
        var e = j;
        while (e < w.len and (std.ascii.isAlphanumeric(w[e]) or w[e] == '_')) e += 1;
        i.* = e;
        try emit(b, sh.getVar(w[j..e]) orelse "", quoted);
        return;
    }
    i.* = j + 1;
    switch (c) {
        '?' => {
            var buf: [8]u8 = undefined;
            try emit(b, std.fmt.bufPrint(&buf, "{d}", .{sh.status}) catch unreachable, quoted);
        },
        '$' => {
            var buf: [16]u8 = undefined;
            try emit(b, std.fmt.bufPrint(&buf, "{d}", .{sh.pid}) catch unreachable, quoted);
        },
        '!' => {
            var buf: [16]u8 = undefined;
            try emit(b, std.fmt.bufPrint(&buf, "{d}", .{sh.last_bg}) catch unreachable, quoted);
        },
        '#' => {
            var buf: [8]u8 = undefined;
            try emit(b, std.fmt.bufPrint(&buf, "{d}", .{sh.params.len}) catch unreachable, quoted);
        },
        '0'...'9' => {
            const n = c - '0';
            if (n == 0) try emit(b, sh.arg0, quoted) else if (n <= sh.params.len) try emit(b, sh.params[n - 1], quoted);
        },
        '@', '*' => {
            if (quoted and c == '@') { // "$@": one field per parameter
                for (sh.params, 0..) |p, k| {
                    if (k > 0) try b.endField();
                    try b.lit(p, true);
                }
            } else {
                for (sh.params, 0..) |p, k| {
                    if (k > 0) try emit(b, " ", quoted);
                    try emit(b, p, quoted);
                }
            }
        },
        else => try b.lit("$", true), // a lone $ stays a $; the next character is handled by the caller's loop
    }
    if (c != '?' and c != '$' and c != '!' and c != '#' and c != '@' and c != '*' and !(c >= '0' and c <= '9')) i.* = j; // not consumed
}

fn expandSingleInner(sh: *Shell, a: Allocator, raw: []const u8) Error![]const u8 {
    return expandSingle(sh, a, raw);
}

/// ${name}, ${#name}, ${name:-w}, ${name-w}, ${name:+w}, ${name+w}, ${name:=w}
fn braced(sh: *Shell, b: *Builder, body: []const u8, quoted: bool) Error!void {
    if (body.len > 1 and body[0] == '#') {
        var buf: [24]u8 = undefined;
        const v = sh.getVar(body[1..]) orelse "";
        return emit(b, std.fmt.bufPrint(&buf, "{d}", .{v.len}) catch unreachable, quoted);
    }
    var e: usize = 0;
    while (e < body.len and (std.ascii.isAlphanumeric(body[e]) or body[e] == '_' or (e == 0 and std.mem.indexOfScalar(u8, "?$!#@*", body[e]) != null))) e += 1;
    const name = body[0..e];
    const rest = body[e..];
    const special = name.len == 1 and std.mem.indexOfScalar(u8, "?$!#@*0123456789", name[0]) != null;
    var val: ?[]const u8 = null;
    if (special) {
        var tmp: std.ArrayList(u8) = .empty;
        var pos2: usize = 0;
        const syn = try std.fmt.allocPrint(b.a, "${s}", .{name});
        var bb: Builder = .{ .a = b.a, .split_enabled = false };
        try dollar(sh, &bb, syn, &pos2, true);
        try tmp.appendSlice(b.a, bb.cur.items);
        val = tmp.items;
    } else val = sh.getVar(name);
    if (rest.len == 0) return emit(b, val orelse "", quoted);
    if (rest[0] == '#' or rest[0] == '%') { // ${v#pat} ${v##pat} ${v%pat} ${v%%pat}: remove a matching prefix or suffix
        const prefix = rest[0] == '#';
        const longest = rest.len > 1 and rest[1] == rest[0];
        const pat = try expandSingle(sh, b.a, rest[(if (longest) @as(usize, 2) else 1)..]);
        const flags = try b.a.alloc(bool, pat.len);
        @memset(flags, false);
        const v = val orelse "";
        var cut: usize = if (prefix) 0 else v.len; // how much of v survives: v[cut..] (prefix) or v[0..cut] (suffix)
        var found = false;
        var k: usize = 0;
        while (k <= v.len) : (k += 1) {
            const n = if (prefix) (if (longest) v.len - k else k) else (if (longest) k else v.len - k);
            const part = if (prefix) v[0..n] else v[n..];
            if (fnmatch(pat, flags, part)) {
                cut = n;
                found = true;
                break;
            }
        }
        if (!found) return emit(b, v, quoted);
        return emit(b, if (prefix) v[cut..] else v[0..cut], quoted);
    }
    const colon = rest[0] == ':';
    const op = if (colon) (if (rest.len > 1) rest[1] else 0) else rest[0];
    const word = if (colon) (if (rest.len > 2) rest[2..] else "") else rest[1..];
    const unset_or_null = if (colon) (val == null or val.?.len == 0) else val == null;
    switch (op) {
        '-' => if (unset_or_null) try emit(b, try expandSingle(sh, b.a, word), quoted) else try emit(b, val.?, quoted),
        '+' => if (!unset_or_null) try emit(b, try expandSingle(sh, b.a, word), quoted),
        '=' => if (unset_or_null) {
            const v = try expandSingle(sh, b.a, word);
            sh.setVar(name, v, false);
            try emit(b, v, quoted);
        } else try emit(b, val.?, quoted),
        else => {
            sys.err("zish: ${{{s}}}: bad substitution\n", .{body});
            return error.BadSubstitution;
        },
    }
}

// ---- pathname expansion ----------------------------------------------------------------------------------------

fn hasGlob(f: Field) bool {
    for (f.text, 0..) |c, k| if (!f.quoted[k] and (c == '*' or c == '?' or c == '[')) return true;
    return false;
}

/// Does `name` match the pattern `pat` (with per-byte quoted flags: a quoted byte is always literal)?
pub fn fnmatch(pat: []const u8, pq: []const bool, name: []const u8) bool {
    if (pat.len == 0) return name.len == 0;
    const c = pat[0];
    if (!pq[0]) {
        if (c == '*') {
            var k: usize = 0;
            while (k <= name.len) : (k += 1) if (fnmatch(pat[1..], pq[1..], name[k..])) return true;
            return false;
        }
        if (c == '?') return name.len > 0 and fnmatch(pat[1..], pq[1..], name[1..]);
        if (c == '[') {
            if (name.len == 0) return false;
            var j: usize = 1;
            var neg = false;
            if (j < pat.len and (pat[j] == '!' or pat[j] == '^')) {
                neg = true;
                j += 1;
            }
            var hit = false;
            var first = true;
            while (j < pat.len and (pat[j] != ']' or first)) {
                first = false;
                if (j + 2 < pat.len and pat[j + 1] == '-' and pat[j + 2] != ']') {
                    if (name[0] >= pat[j] and name[0] <= pat[j + 2]) hit = true;
                    j += 3;
                } else {
                    if (name[0] == pat[j]) hit = true;
                    j += 1;
                }
            }
            if (j >= pat.len) return name[0] == '[' and fnmatch(pat[1..], pq[1..], name[1..]); // no closing ]: a literal [
            return hit != neg and fnmatch(pat[j + 1 ..], pq[j + 1 ..], name[1..]);
        }
    }
    return name.len > 0 and name[0] == c and fnmatch(pat[1..], pq[1..], name[1..]);
}

fn glob(a: Allocator, f: Field) Error!?[]const []const u8 {
    var results: std.ArrayList([]const u8) = .empty;
    const absolute = f.text.len > 0 and f.text[0] == '/';
    try results.append(a, if (absolute) "/" else "");
    var start: usize = if (absolute) 1 else 0;
    while (start <= f.text.len) {
        const end = std.mem.indexOfScalarPos(u8, f.text, start, '/') orelse f.text.len;
        const comp = f.text[start..end];
        const cq = f.quoted[start..end];
        var any_special = false;
        for (comp, 0..) |c, k| if (!cq[k] and (c == '*' or c == '?' or c == '[')) {
            any_special = true;
        };
        var next: std.ArrayList([]const u8) = .empty;
        for (results.items) |base| {
            if (!any_special) {
                try next.append(a, try joinPath(a, base, comp));
                continue;
            }
            const dir_z = try a.dupeSentinel(u8, if (base.len == 0) "." else base, 0);
            const listed = sys.listDir(a, dir_z) orelse continue;
            // a pattern that starts with a literal dot also matches . and .. (as dash does)
            const dots: []const []const u8 = if (comp.len > 0 and comp[0] == '.' and !cq[0]) &.{ ".", ".." } else &.{};
            var all_names: std.ArrayList([]const u8) = .empty;
            try all_names.appendSlice(a, dots);
            try all_names.appendSlice(a, listed);
            for (all_names.items) |n| {
                if (n[0] == '.' and !(comp.len > 0 and comp[0] == '.' and !cq[0])) continue;
                if (fnmatch(comp, cq, n)) try next.append(a, try joinPath(a, base, n));
            }
        }
        results = next;
        if (end >= f.text.len) break;
        // a trailing "/" after a glob keeps only directories: handled by the existence check below
        start = end + 1;
        if (start == f.text.len) { // pattern ends with '/'
            for (results.items, 0..) |r, k| results.items[k] = try std.fmt.allocPrint(a, "{s}/", .{r});
            break;
        }
    }
    var kept: std.ArrayList([]const u8) = .empty;
    for (results.items) |r| {
        const z = try a.dupeSentinel(u8, r, 0);
        var st: std.os.linux.Statx = undefined;
        if (sys.errno(std.os.linux.statx(std.os.linux.AT.FDCWD, z.ptr, std.os.linux.AT.SYMLINK_NOFOLLOW, .{ .TYPE = true }, &st)) == .SUCCESS) try kept.append(a, r);
    }
    if (kept.items.len == 0) return null;
    if (!(config.bug.len > 0 and std.mem.eql(u8, config.bug, "unsorted_glob"))) { // the bug: leave the directory order
        std.mem.sort([]const u8, kept.items, {}, struct {
            fn lt(_: void, x: []const u8, y: []const u8) bool {
                return std.mem.order(u8, x, y) == .lt;
            }
        }.lt);
    }
    return kept.items;
}

fn joinPath(a: Allocator, base: []const u8, name: []const u8) ![]const u8 {
    if (base.len == 0) return a.dupe(u8, name);
    if (base[base.len - 1] == '/') return std.fmt.allocPrint(a, "{s}{s}", .{ base, name });
    return std.fmt.allocPrint(a, "{s}/{s}", .{ base, name });
}

test "fnmatch" {
    const f: [16]bool = @splat(false);
    try std.testing.expect(fnmatch("*.txt", f[0..5], "a.txt"));
    try std.testing.expect(!fnmatch("*.txt", f[0..5], "a.tx"));
    try std.testing.expect(fnmatch("a?c", f[0..3], "abc"));
    try std.testing.expect(fnmatch("[a-c]x", f[0..6], "bx"));
    try std.testing.expect(!fnmatch("[!a-c]x", f[0..7], "bx"));
    const q = [_]bool{ true, false };
    try std.testing.expect(!fnmatch("**", &q, "ab")); // the first * is quoted: a literal star
    try std.testing.expect(fnmatch("**", &q, "*ab"));
}
