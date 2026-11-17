//! fsutil.zig: small helpers for the Chapter 10 utilities: file types, permission strings, path joining.
const std = @import("std");
const sys = @import("sys");
const linux = std.os.linux;

pub fn typeChar(mode: u32) u8 {
    return switch (mode & linux.S.IFMT) {
        linux.S.IFREG => '-',
        linux.S.IFDIR => 'd',
        linux.S.IFLNK => 'l',
        linux.S.IFCHR => 'c',
        linux.S.IFBLK => 'b',
        linux.S.IFIFO => 'p',
        linux.S.IFSOCK => 's',
        else => '?',
    };
}

/// "drwxr-xr-x" for a mode, with the setuid/setgid/sticky bits shown as `s`/`S`/`t`/`T` like ls(1).
pub fn modeString(mode: u32) [10]u8 {
    var s: [10]u8 = undefined;
    s[0] = typeChar(mode);
    const rwx = "rwxrwxrwx";
    for (0..9) |i| {
        const bit: u32 = @as(u32, 1) << @intCast(8 - i);
        s[1 + i] = if (mode & bit != 0) rwx[i] else '-';
    }
    if (mode & linux.S.ISUID != 0) s[3] = if (s[3] == 'x') 's' else 'S';
    if (mode & linux.S.ISGID != 0) s[6] = if (s[6] == 'x') 's' else 'S';
    if (mode & linux.S.ISVTX != 0) s[9] = if (s[9] == 'x') 't' else 'T';
    return s;
}

/// Sorted names of a directory (the kernel returns them in no useful order: sort for repeatable output).
pub fn sortedNames(arena: std.mem.Allocator, dir: sys.Fd) ![][:0]const u8 {
    var it: sys.DirIter = .{ .fd = dir };
    var list: std.ArrayList([:0]const u8) = .empty;
    while (try it.next()) |e| try list.append(arena, try arena.dupeSentinel(u8, e.name, 0));
    const items = try list.toOwnedSlice(arena);
    std.mem.sort([:0]const u8, items, {}, struct {
        fn lt(_: void, a: [:0]const u8, b: [:0]const u8) bool {
            return std.mem.lessThan(u8, a, b);
        }
    }.lt);
    return items;
}

pub fn joinZ(arena: std.mem.Allocator, a: []const u8, b: []const u8) ![:0]u8 {
    if (a.len == 0 or std.mem.eql(u8, a, ".")) return arena.dupeSentinel(u8, b, 0);
    if (a[a.len - 1] == '/') return std.fmt.allocPrintSentinel(arena, "{s}{s}", .{ a, b }, 0);
    return std.fmt.allocPrintSentinel(arena, "{s}/{s}", .{ a, b }, 0);
}
