//! libtab: a small string table with a C ABI.  One source file serves four revisions of the library (section 23.8):
//!   10 = 1.0   11 = 1.1 (adds tab_count and the max_entries option)
//!   12 = 1.2   a MISTAKE: tab_stats grows but the soname stays libtab.so.1 (section 23.9)
//!   20 = 2.0   the honest break: tab_stats grows, tab_del is renamed tab_remove, soname libtab.so.2
const std = @import("std");
const options = @import("options");
const rev: u32 = options.rev;
const leak: bool = options.leak; // section 23.5: an extra exported function that is NOT part of the interface

pub const AllocFn = *const fn (usize) callconv(.c) ?*anyopaque;
pub const FreeFn = *const fn (?*anyopaque) callconv(.c) void;

/// What the caller passes to tab_open.  `size` first: the caller says how much of the struct it knows (section 23.4).
pub const Options = if (rev >= 11) extern struct {
    size: usize,
    alloc: ?AllocFn,
    release: ?FreeFn,
    max_entries: usize,
} else extern struct {
    size: usize,
    alloc: ?AllocFn,
    release: ?FreeFn,
};

pub const Stats = if (rev == 12 or rev == 20) extern struct {
    entries: u64,
    bytes: u64,
} else extern struct {
    entries: u32,
    bytes: u32,
};

const Entry = struct { key: [*:0]u8, value: [*:0]u8 };

/// The library's private state.  C sees only `struct tab *`: the layout can change in any release.
const Tab = struct {
    alloc: AllocFn,
    release: FreeFn,
    entries: ?[*]Entry,
    len: usize,
    cap: usize,
    max: usize,
    bytes: usize,
};

const OK: c_int = 0;
const ENOMEM: c_int = -1;
const ENOTFOUND: c_int = -2;
const EINVAL: c_int = -3;
const EFULL: c_int = -4;

fn defaultAlloc(n: usize) callconv(.c) ?*anyopaque {
    return std.c.malloc(n);
}
fn defaultFree(p: ?*anyopaque) callconv(.c) void {
    std.c.free(p);
}

fn dup(t: *Tab, s: [*:0]const u8) ?[*:0]u8 {
    const n = std.mem.len(s);
    const p: [*]u8 = @ptrCast(t.alloc(n + 1) orelse return null);
    @memcpy(p[0 .. n + 1], s[0 .. n + 1]);
    t.bytes += n + 1;
    return @ptrCast(p);
}

fn drop(t: *Tab, s: [*:0]u8) void {
    t.bytes -= std.mem.len(s) + 1;
    t.release(s);
}

fn find(t: *const Tab, key: [*:0]const u8) ?usize {
    const es = t.entries orelse return null;
    for (es[0..t.len], 0..) |e, i| {
        if (std.mem.eql(u8, std.mem.span(e.key), std.mem.span(key))) return i;
    }
    return null;
}

/// Create a table.  `opts` may be NULL (all defaults).  On success *out owns the table: free it with tab_close.
export fn tab_open(opts: ?*const Options, out: ?*?*Tab) callconv(.c) c_int {
    const o = out orelse return EINVAL;
    o.* = null;
    var alloc: AllocFn = defaultAlloc;
    var release: FreeFn = defaultFree;
    var max: usize = 0;
    if (opts) |p| {
        if (p.size < @sizeOf(usize) * 3) return EINVAL; // not even the 1.0 struct
        if (p.alloc) |a| alloc = a;
        if (p.release) |r| release = r;
        if (comptime rev >= 11) {
            // max_entries exists only if the CALLER's struct is big enough to contain it
            if (p.size >= @offsetOf(Options, "max_entries") + @sizeOf(usize)) max = p.max_entries;
        }
    }
    const t: *Tab = @ptrCast(@alignCast(alloc(@sizeOf(Tab)) orelse return ENOMEM));
    t.* = .{ .alloc = alloc, .release = release, .entries = null, .len = 0, .cap = 0, .max = max, .bytes = 0 };
    o.* = t;
    return OK;
}

export fn tab_close(tab: ?*Tab) callconv(.c) void {
    const t = tab orelse return;
    if (t.entries) |es| {
        for (es[0..t.len]) |e| {
            t.release(e.key);
            t.release(e.value);
        }
        t.release(es);
    }
    const rel = t.release;
    rel(t);
}

/// Store a copy of key and value.  An existing key gets the new value.
export fn tab_put(tab: ?*Tab, key: ?[*:0]const u8, value: ?[*:0]const u8) callconv(.c) c_int {
    const t = tab orelse return EINVAL;
    const k = key orelse return EINVAL;
    const v = value orelse return EINVAL;
    if (find(t, k)) |i| {
        const nv = dup(t, v) orelse return ENOMEM;
        drop(t, t.entries.?[i].value);
        t.entries.?[i].value = nv;
        return OK;
    }
    if (t.max != 0 and t.len >= t.max) return EFULL;
    if (t.len == t.cap) {
        const ncap = if (t.cap == 0) 4 else t.cap * 2;
        const raw = t.alloc(ncap * @sizeOf(Entry)) orelse return ENOMEM;
        const ne: [*]Entry = @ptrCast(@alignCast(raw));
        if (t.entries) |old| {
            @memcpy(ne[0..t.len], old[0..t.len]);
            t.release(old);
        }
        t.entries = ne;
        t.cap = ncap;
    }
    const nk = dup(t, k) orelse return ENOMEM;
    const nv = dup(t, v) orelse {
        drop(t, nk);
        return ENOMEM;
    };
    t.entries.?[t.len] = .{ .key = nk, .value = nv };
    t.len += 1;
    return OK;
}

/// Look a key up.  *value points INTO the table: it is valid until the next tab_put, tab_del or tab_close (the caller must not free it).
export fn tab_get(tab: ?*const Tab, key: ?[*:0]const u8, value: ?*?[*:0]const u8) callconv(.c) c_int {
    const t = tab orelse return EINVAL;
    const k = key orelse return EINVAL;
    const i = find(t, k) orelse return ENOTFOUND;
    if (value) |v| v.* = t.entries.?[i].value;
    return OK;
}

fn removeImpl(tab: ?*Tab, key: ?[*:0]const u8) c_int {
    const t = tab orelse return EINVAL;
    const k = key orelse return EINVAL;
    const i = find(t, k) orelse return ENOTFOUND;
    const es = t.entries.?;
    drop(t, es[i].key);
    drop(t, es[i].value);
    std.mem.copyForwards(Entry, es[i .. t.len - 1], es[i + 1 .. t.len]);
    t.len -= 1;
    return OK;
}

comptime {
    // the 2.0 name for tab_del; 1.x keeps the old name (section 23.8)
    if (rev == 20) {
        @export(&tab_remove, .{ .name = "tab_remove" });
    } else {
        @export(&tab_del, .{ .name = "tab_del" });
    }
    if (rev >= 11) @export(&tab_count, .{ .name = "tab_count" });
    if (leak) @export(&tab_debug_dump, .{ .name = "tab_debug_dump" });
}

/// An internal helper that somebody exported "just for debugging".
fn tab_debug_dump(tab: ?*const Tab) callconv(.c) usize {
    return if (tab) |t| t.bytes else 0;
}

fn tab_del(tab: ?*Tab, key: ?[*:0]const u8) callconv(.c) c_int {
    return removeImpl(tab, key);
}
fn tab_remove(tab: ?*Tab, key: ?[*:0]const u8) callconv(.c) c_int {
    return removeImpl(tab, key);
}
fn tab_count(tab: ?*const Tab) callconv(.c) usize {
    return if (tab) |t| t.len else 0;
}

pub const VisitFn = *const fn (key: [*:0]const u8, value: [*:0]const u8, user: ?*anyopaque) callconv(.c) c_int;

/// Call `visit` for every entry in insertion order.  Stops at the first non-zero result and returns it.
export fn tab_foreach(tab: ?*const Tab, visit: ?VisitFn, user: ?*anyopaque) callconv(.c) c_int {
    const t = tab orelse return EINVAL;
    const f = visit orelse return EINVAL;
    if (t.entries) |es| {
        for (es[0..t.len]) |e| {
            const r = f(e.key, e.value, user);
            if (r != 0) return r;
        }
    }
    return OK;
}

export fn tab_stats_get(tab: ?*const Tab, out: ?*Stats) callconv(.c) c_int {
    const t = tab orelse return EINVAL;
    const s = out orelse return EINVAL;
    s.entries = @intCast(t.len);
    s.bytes = @intCast(t.bytes);
    return OK;
}

export fn tab_strerror(code: c_int) callconv(.c) [*:0]const u8 {
    return switch (code) {
        OK => "ok",
        ENOMEM => "out of memory",
        ENOTFOUND => "no such key",
        EINVAL => "invalid argument",
        EFULL => "table is full",
        else => "unknown error",
    };
}

export fn tab_version() callconv(.c) [*:0]const u8 {
    return switch (rev) {
        10 => "1.0.0",
        11 => "1.1.0",
        12 => "1.2.0",
        20 => "2.0.0",
        else => unreachable,
    };
}

// ---- unit tests (revision 1.1; `zig build test`) ----

fn testOpen(o: ?*const Options) !*Tab {
    var t: ?*Tab = null;
    try std.testing.expectEqual(OK, tab_open(o, &t));
    return t.?;
}

test "put, get, replace, delete keep insertion order" {
    const t = try testOpen(null);
    defer tab_close(t);
    try std.testing.expectEqual(OK, tab_put(t, "a", "1"));
    try std.testing.expectEqual(OK, tab_put(t, "b", "2"));
    try std.testing.expectEqual(OK, tab_put(t, "a", "3"));
    var v: ?[*:0]const u8 = null;
    try std.testing.expectEqual(OK, tab_get(t, "a", &v));
    try std.testing.expectEqualStrings("3", std.mem.span(v.?));
    try std.testing.expectEqual(@as(usize, 2), tab_count(t));
    try std.testing.expectEqual(OK, tab_del(t, "a"));
    try std.testing.expectEqual(ENOTFOUND, tab_get(t, "a", &v));
    try std.testing.expectEqual(ENOTFOUND, tab_del(t, "a"));
    var s: Stats = undefined;
    try std.testing.expectEqual(OK, tab_stats_get(t, &s));
    try std.testing.expectEqual(@as(u32, 1), s.entries);
    try std.testing.expectEqual(@as(u32, 4), s.bytes); // "b" + NUL and "2" + NUL
}

test "max_entries counts only if the caller's struct is big enough to contain it" {
    var big = Options{ .size = @sizeOf(Options), .alloc = null, .release = null, .max_entries = 1 };
    const t1 = try testOpen(&big);
    defer tab_close(t1);
    try std.testing.expectEqual(OK, tab_put(t1, "a", "1"));
    try std.testing.expectEqual(EFULL, tab_put(t1, "b", "2"));
    // the same struct, but the caller says it only knows the 1.0 part (three words): max_entries is ignored
    var old = big;
    old.size = 3 * @sizeOf(usize);
    const t2 = try testOpen(&old);
    defer tab_close(t2);
    try std.testing.expectEqual(OK, tab_put(t2, "a", "1"));
    try std.testing.expectEqual(OK, tab_put(t2, "b", "2"));
}

test "bad arguments are errors, not crashes" {
    try std.testing.expectEqual(EINVAL, tab_open(null, null));
    var tiny = Options{ .size = 8, .alloc = null, .release = null, .max_entries = 0 };
    var t: ?*Tab = null;
    try std.testing.expectEqual(EINVAL, tab_open(&tiny, &t));
    try std.testing.expect(t == null);
    try std.testing.expectEqual(EINVAL, tab_put(null, "a", "b"));
    tab_close(null); // allowed
}

test "foreach stops at the first non-zero result" {
    const t = try testOpen(null);
    defer tab_close(t);
    inline for (.{ "a", "b", "c" }) |k| _ = tab_put(t, k, "x");
    const S = struct {
        fn visit(_: [*:0]const u8, _: [*:0]const u8, user: ?*anyopaque) callconv(.c) c_int {
            const n: *c_int = @ptrCast(@alignCast(user.?));
            n.* += 1;
            return if (n.* == 2) 7 else 0;
        }
    };
    var n: c_int = 0;
    try std.testing.expectEqual(@as(c_int, 7), tab_foreach(t, S.visit, &n));
    try std.testing.expectEqual(@as(c_int, 2), n);
}
