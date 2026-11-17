//! hcheck: which of the usual binary protections does an ELF file have?  Zig 0.17.1, reads the file itself (no readelf).
//!   PIE      the program can be loaded at a random address            (e_type ET_DYN, a "position-independent executable")
//!   NX       the stack is not executable                              (PT_GNU_STACK without the X flag)
//!   RELRO    the relocation tables become read-only after start-up    (PT_GNU_RELRO; "full" if every symbol is bound at start)
//!   canary   functions check a guard value before returning           (the program refers to __stack_chk_fail)
//!   fortify  checked variants of libc calls were used                 (symbols like __memcpy_chk)
//!   wx       a segment that is both writable and executable           (should be "none")
//!   rpath    a library search path baked into the file
const std = @import("std");
const Allocator = std.mem.Allocator;

pub const Report = struct {
    pie: bool,
    static: bool, // no PT_INTERP
    nx: bool,
    nx_note: []const u8,
    relro: enum { none, partial, full },
    canary: bool,
    fortify: bool,
    wx: bool,
    rpath: ?[]const u8,
    rpath_kind: []const u8,
};

const PT_LOAD = 1;
const PT_DYNAMIC = 2;
const PT_INTERP = 3;
const PT_GNU_STACK = 0x6474e551;
const PT_GNU_RELRO = 0x6474e552;
const DT_NULL = 0;
const DT_BIND_NOW = 24;
const DT_RPATH = 15;
const DT_RUNPATH = 29;
const DT_FLAGS = 30;
const DT_FLAGS_1 = 0x6ffffffb;
const DF_BIND_NOW = 0x8;
const DF_1_NOW = 0x1;
const SHT_SYMTAB = 2;
const SHT_DYNSYM = 11;
const SHT_DYNAMIC = 6;

pub const Error = error{ NotElf, NotElf64, Truncated };

fn rd(comptime T: type, b: []const u8, off: usize) Error!T {
    if (off + @sizeOf(T) > b.len) return error.Truncated;
    return std.mem.readInt(T, b[off..][0..@sizeOf(T)], .little);
}

fn cstr(b: []const u8, off: usize) []const u8 {
    if (off >= b.len) return "";
    const end = std.mem.indexOfScalarPos(u8, b, off, 0) orelse b.len;
    return b[off..end];
}

pub fn analyze(b: []const u8) Error!Report {
    if (b.len < 64 or !std.mem.eql(u8, b[0..4], "\x7fELF")) return error.NotElf;
    if (b[4] != 2 or b[5] != 1) return error.NotElf64;
    var r = Report{ .pie = false, .static = true, .nx = false, .nx_note = "no PT_GNU_STACK: the stack defaults to executable", .relro = .none, .canary = false, .fortify = false, .wx = false, .rpath = null, .rpath_kind = "" };
    const e_type = try rd(u16, b, 16);
    r.pie = e_type == 3;
    const phoff: usize = @intCast(try rd(u64, b, 32));
    const shoff: usize = @intCast(try rd(u64, b, 40));
    const phnum = try rd(u16, b, 56);
    const shnum = try rd(u16, b, 60);

    var has_relro = false;
    var dyn_off: ?usize = null;
    var dyn_size: usize = 0;
    for (0..phnum) |i| {
        const p = phoff + i * 56;
        const kind = try rd(u32, b, p);
        const flags = try rd(u32, b, p + 4);
        switch (kind) {
            PT_INTERP => r.static = false,
            PT_GNU_STACK => {
                r.nx = flags & 1 == 0;
                r.nx_note = if (r.nx) "PT_GNU_STACK is read/write" else "PT_GNU_STACK has the X flag";
            },
            PT_GNU_RELRO => has_relro = true,
            PT_LOAD => if (flags & 1 != 0 and flags & 2 != 0) {
                r.wx = true;
            },
            PT_DYNAMIC => {
                dyn_off = @intCast(try rd(u64, b, p + 8));
                dyn_size = @intCast(try rd(u64, b, p + 32));
            },
            else => {},
        }
    }

    var bind_now = false;
    var rpath_off: ?usize = null;
    if (dyn_off) |d| {
        var i: usize = 0;
        while (i + 16 <= dyn_size) : (i += 16) {
            const tag = try rd(i64, b, d + i);
            const val: u64 = try rd(u64, b, d + i + 8);
            switch (tag) {
                DT_NULL => break,
                DT_BIND_NOW => bind_now = true,
                DT_FLAGS => if (val & DF_BIND_NOW != 0) {
                    bind_now = true;
                },
                DT_FLAGS_1 => if (val & DF_1_NOW != 0) {
                    bind_now = true;
                },
                DT_RPATH => {
                    rpath_off = @intCast(val);
                    r.rpath_kind = "RPATH";
                },
                DT_RUNPATH => {
                    rpath_off = @intCast(val);
                    r.rpath_kind = "RUNPATH";
                },
                else => {},
            }
        }
    }
    r.relro = if (!has_relro) .none else if (bind_now) .full else .partial;

    // symbols and the dynamic string table, through the section headers (a file without them just reports "no")
    if (shoff != 0 and shnum != 0) {
        var si: usize = 0;
        while (si < shnum) : (si += 1) {
            const s = shoff + si * 64;
            const kind = try rd(u32, b, s + 4);
            if (kind == SHT_SYMTAB or kind == SHT_DYNSYM) {
                const off: usize = @intCast(try rd(u64, b, s + 24));
                const size: usize = @intCast(try rd(u64, b, s + 32));
                const link = try rd(u32, b, s + 40);
                const str_off: usize = @intCast(try rd(u64, b, shoff + link * 64 + 24));
                var k: usize = 0;
                while (k + 24 <= size) : (k += 24) {
                    const name = cstr(b, str_off + try rd(u32, b, off + k));
                    if (std.mem.eql(u8, name, "__stack_chk_fail") or std.mem.eql(u8, name, "__stack_chk_guard")) r.canary = true;
                    if (name.len > 6 and std.mem.startsWith(u8, name, "__") and std.mem.endsWith(u8, name, "_chk") and !std.mem.eql(u8, name, "__stack_chk_fail")) r.fortify = true;
                }
            }
            if (kind == SHT_DYNAMIC and rpath_off != null) {
                const link = try rd(u32, b, s + 40);
                const str_off: usize = @intCast(try rd(u64, b, shoff + link * 64 + 24));
                r.rpath = cstr(b, str_off + rpath_off.?);
            }
        }
    }
    return r;
}

fn yn(v: bool) []const u8 {
    return if (v) "yes" else "no";
}

pub fn main(init: std.process.Init) !void {
    const gpa = init.arena.allocator();
    const io = init.io;
    var args = init.minimal.args.iterate();
    _ = args.next();
    const path = args.next() orelse {
        std.debug.print("usage: hcheck FILE\n", .{});
        std.process.exit(2);
    };
    const bytes = std.Io.Dir.cwd().readFileAlloc(io, path, gpa, .limited(256 << 20)) catch |e| {
        std.debug.print("hcheck: {s}: {s}\n", .{ path, @errorName(e) });
        std.process.exit(1);
    };
    const r = analyze(bytes) catch |e| {
        std.debug.print("hcheck: {s}: {s}\n", .{ path, @errorName(e) });
        std.process.exit(1);
    };
    var buf: [1024]u8 = undefined;
    var w = std.Io.File.stdout().writer(io, &buf);
    const out = &w.interface;
    try out.print("pie:     {s}{s}\n", .{ yn(r.pie), if (r.pie and r.static) " (static-pie: no interpreter)" else "" });
    try out.print("nx:      {s}  ({s})\n", .{ yn(r.nx), r.nx_note });
    try out.print("relro:   {s}\n", .{@tagName(r.relro)});
    try out.print("canary:  {s}\n", .{yn(r.canary)});
    try out.print("fortify: {s}\n", .{yn(r.fortify)});
    try out.print("wx:      {s}\n", .{if (r.wx) "a segment is writable and executable" else "none"});
    if (r.rpath) |p| try out.print("rpath:   {s} {s}\n", .{ r.rpath_kind, p }) else try out.print("rpath:   none\n", .{});
    try out.flush();
}

test "the test binary is an ELF file and hcheck can read it" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    const bytes = try std.Io.Dir.cwd().readFileAlloc(io, "/proc/self/exe", gpa, .limited(512 << 20));
    defer gpa.free(bytes);
    const r = try analyze(bytes);
    try std.testing.expect(r.nx); // Zig marks the stack non-executable
}

test "a file that is not ELF is refused" {
    try std.testing.expectError(error.NotElf, analyze("this is not an ELF file, it is just text of a certain length........................"));
}
