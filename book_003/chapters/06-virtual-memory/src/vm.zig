//! Reading a process's address space from the kernel: /proc/PID/maps (the regions), /proc/PID/pagemap (one 64-bit word per
//! page), /proc/PID/smaps_rollup (the totals). Nothing here needs privilege for a process of your own.
const std = @import("std");
const linux = std.os.linux;
const sys = @import("sys.zig");

pub const Region = struct {
    start: usize,
    end: usize,
    perms: [4]u8, // "rwxp": read, write, execute, and p = private (copy-on-write) or s = shared
    offset: u64,
    inode: u64,
    name: []const u8, // a path, "[heap]", "[stack]", "[vdso]", ... or empty for an anonymous mapping

    pub fn size(r: Region) usize {
        return r.end - r.start;
    }
    pub fn readable(r: Region) bool {
        return r.perms[0] == 'r';
    }
    pub fn writable(r: Region) bool {
        return r.perms[1] == 'w';
    }
    pub fn executable(r: Region) bool {
        return r.perms[2] == 'x';
    }
    pub fn shared(r: Region) bool {
        return r.perms[3] == 's';
    }
};

pub const Kind = enum { text, rodata, data, heap, stack, vdso, anon, other };

/// One line of /proc/PID/maps:  `5589b5e00000-5589b5e22000 r-xp 00001000 fd:01 1234   /path/to/file`
pub fn parseLine(line: []const u8) !Region {
    var it = std.mem.tokenizeScalar(u8, line, ' ');
    const range = it.next() orelse return error.BadMaps;
    const dash = std.mem.indexOfScalar(u8, range, '-') orelse return error.BadMaps;
    const perms = it.next() orelse return error.BadMaps;
    if (perms.len != 4) return error.BadMaps;
    const offset = it.next() orelse return error.BadMaps;
    _ = it.next() orelse return error.BadMaps; // device
    const inode = it.next() orelse return error.BadMaps;
    // the name is the rest of the line after the inode, and may contain spaces
    const rest = line[it.index..];
    return .{
        .start = try std.fmt.parseInt(usize, range[0..dash], 16),
        .end = try std.fmt.parseInt(usize, range[dash + 1 ..], 16),
        .perms = perms[0..4].*,
        .offset = try std.fmt.parseInt(u64, offset, 16),
        .inode = try std.fmt.parseInt(u64, inode, 10),
        .name = std.mem.trim(u8, rest, " "),
    };
}

/// Iterate over the regions of a maps text.
pub const Maps = struct {
    lines: std.mem.SplitIterator(u8, .scalar),

    pub fn init(text: []const u8) Maps {
        return .{ .lines = std.mem.splitScalar(u8, text, '\n') };
    }

    pub fn next(m: *Maps) ?Region {
        while (m.lines.next()) |l| {
            if (l.len == 0) continue;
            return parseLine(l) catch continue;
        }
        return null;
    }
};

pub fn readMaps(pid_text: []const u8, buf: []u8) ![]u8 {
    var path: [64:0]u8 = undefined;
    return sys.readFile(try std.fmt.bufPrintSentinel(&path, "/proc/{s}/maps", .{pid_text}, 0), buf);
}

/// What a region is for, from its permissions and name (the kernel does not label text and data: this is the usual reading).
pub fn kindOf(r: Region) Kind {
    if (std.mem.eql(u8, r.name, "[heap]")) return .heap;
    if (std.mem.eql(u8, r.name, "[stack]")) return .stack;
    if (std.mem.eql(u8, r.name, "[vdso]") or std.mem.eql(u8, r.name, "[vvar]") or std.mem.eql(u8, r.name, "[vsyscall]")) return .vdso;
    if (r.name.len > 0 and r.name[0] == '[') return .other;
    if (r.executable()) return .text;
    if (r.name.len == 0) return .anon;
    if (r.writable()) return .data;
    if (r.readable()) return .rodata;
    return .other;
}

pub fn findRegion(text: []const u8, addr: usize) ?Region {
    var it = Maps.init(text);
    while (it.next()) |r| if (addr >= r.start and addr < r.end) return r;
    return null;
}

/// The bits of one /proc/PID/pagemap entry (Documentation/admin-guide/mm/pagemap.rst). Without privilege the page frame
/// number reads as zero; the flags are all there.
pub const PageInfo = struct {
    raw: u64,

    pub fn present(p: PageInfo) bool {
        return p.raw >> 63 & 1 == 1;
    }
    pub fn swapped(p: PageInfo) bool {
        return p.raw >> 62 & 1 == 1;
    }
    /// A file page or a shared anonymous page (as opposed to private anonymous memory).
    pub fn fileOrShared(p: PageInfo) bool {
        return p.raw >> 61 & 1 == 1;
    }
    /// Mapped by this process only (and not shared with another): false right after a fork until one side writes.
    pub fn exclusive(p: PageInfo) bool {
        return p.raw >> 56 & 1 == 1;
    }
    pub fn softDirty(p: PageInfo) bool {
        return p.raw >> 55 & 1 == 1;
    }
};

/// The pagemap entry of the page that contains `addr`, in the process `pid_text` ("self" or a number).
pub fn pageInfo(pid_text: []const u8, addr: usize) !PageInfo {
    var path: [64:0]u8 = undefined;
    const p = try std.fmt.bufPrintSentinel(&path, "/proc/{s}/pagemap", .{pid_text}, 0);
    const fd: i32 = @intCast(try sys.check(linux.openat(linux.AT.FDCWD, p.ptr, .{ .ACCMODE = .RDONLY, .CLOEXEC = true }, 0)));
    defer _ = linux.close(fd);
    var word: [8]u8 = undefined;
    const n = try sys.check(linux.pread(fd, &word, 8, @intCast(addr / sys.pageSize() * 8)));
    if (n != 8) return error.ShortRead;
    return .{ .raw = std.mem.readInt(u64, &word, .little) };
}

/// How many pages of [addr, addr + len) are in physical memory right now.
pub fn residentPages(addr: usize, len: usize) !usize {
    var n: usize = 0;
    var a = addr;
    while (a < addr + len) : (a += sys.pageSize()) {
        if ((try pageInfo("self", a)).present()) n += 1;
    }
    return n;
}

/// Minor and major page faults so far (getrusage): a minor fault is resolved without disk I/O.
pub fn faults() struct { minor: usize, major: usize } {
    var ru: linux.rusage = undefined;
    _ = linux.getrusage(linux.rusage.SELF, &ru);
    return .{ .minor = @intCast(ru.minflt), .major = @intCast(ru.majflt) };
}

test "parseLine: a file-backed line, an anonymous line, a name with spaces" {
    const a = try parseLine("5589b5e00000-5589b5e22000 r-xp 00001000 fd:01 1234   /usr/bin/some program");
    try std.testing.expectEqual(@as(usize, 0x5589b5e00000), a.start);
    try std.testing.expectEqual(@as(usize, 0x22000), a.size());
    try std.testing.expectEqual(@as(u64, 0x1000), a.offset);
    try std.testing.expectEqual(@as(u64, 1234), a.inode);
    try std.testing.expectEqualStrings("/usr/bin/some program", a.name);
    try std.testing.expect(a.executable() and a.readable() and !a.writable() and !a.shared());
    try std.testing.expectEqual(Kind.text, kindOf(a));
    const b = try parseLine("7f0000000000-7f0000004000 rw-p 00000000 00:00 0 ");
    try std.testing.expectEqualStrings("", b.name);
    try std.testing.expectEqual(Kind.anon, kindOf(b));
    const h = try parseLine("0a000000-0a021000 rw-p 00000000 00:00 0                          [heap]");
    try std.testing.expectEqual(Kind.heap, kindOf(h));
}

test "kindOf" {
    const f = struct {
        fn k(l: []const u8) Kind {
            return kindOf(parseLine(l) catch unreachable);
        }
    }.k;
    try std.testing.expectEqual(Kind.rodata, f("1000-2000 r--p 00000000 08:01 5 /bin/x"));
    try std.testing.expectEqual(Kind.data, f("2000-3000 rw-p 00001000 08:01 5 /bin/x"));
    try std.testing.expectEqual(Kind.stack, f("7ffc0000-7ffe0000 rw-p 00000000 00:00 0 [stack]"));
    try std.testing.expectEqual(Kind.vdso, f("7ffe0000-7ffe2000 r-xp 00000000 00:00 0 [vdso]"));
}

test "our own maps contain a stack, and findRegion finds a local variable in it" {
    var buf: [64 * 1024]u8 = undefined;
    const text = try readMaps("self", &buf);
    var local: u32 = 0;
    const r = findRegion(text, @intFromPtr(&local)) orelse return error.NotFound;
    try std.testing.expectEqual(Kind.stack, kindOf(r));
}

test "pagemap: an untouched anonymous page is absent, a touched one is present and exclusive" {
    const ps = sys.pageSize();
    const m = try sys.mmap(2 * ps, .{ .READ = true, .WRITE = true }, .{ .TYPE = .PRIVATE, .ANONYMOUS = true }, -1, 0);
    defer sys.munmap(m);
    try std.testing.expect(!(try pageInfo("self", @intFromPtr(m.ptr))).present());
    m[0] = 1;
    const p = try pageInfo("self", @intFromPtr(m.ptr));
    try std.testing.expect(p.present() and p.exclusive());
    try std.testing.expect(!(try pageInfo("self", @intFromPtr(m.ptr) + ps)).present());
    try std.testing.expectEqual(@as(usize, 1), try residentPages(@intFromPtr(m.ptr), 2 * ps));
}
