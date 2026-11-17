//! cli.zig: what the four utilities of the suite share: an option parser, a buffered standard output, an input source
//! (a file or standard input) and the error texts. Zig 0.17.1, raw system calls through Chapter 10's sys.zig.
const std = @import("std");
const linux = std.os.linux;
const sys = @import("sys");

/// One option of a utility: `-n`, `--number`, with or without an argument.
pub const Opt = struct { short: u8 = 0, long: []const u8 = "", arg: bool = false };

/// What the parser hands back, one item at a time, in command-line order.
pub const Item = union(enum) {
    /// An option: its index in the utility's table, and its argument if it takes one.
    opt: struct { index: usize, arg: ?[]const u8 },
    /// A file name, or the pattern: anything that is not an option (a lone `-` is an operand).
    operand: []const u8,
};

/// The parser follows the GNU conventions the tests rely on: clustered short options (`-ns`), an attached or separate
/// argument (`-n5`, `-n 5`, `--lines=5`, `--lines 5`), `--` ends the options, options may follow operands.
pub const Parser = struct {
    name: []const u8,
    table: []const Opt,
    args: []const []const u8,
    i: usize = 0,
    cluster: []const u8 = "", // the rest of a `-abc` argument being unpacked
    only_operands: bool = false,

    pub fn init(name: []const u8, table: []const Opt, args: []const []const u8) Parser {
        return .{ .name = name, .table = table, .args = args };
    }

    /// The next option or operand; null at the end; error.Usage after the message has been printed to standard error.
    pub fn next(p: *Parser) error{Usage}!?Item {
        if (p.cluster.len > 0) return p.shortFromCluster();
        if (p.i >= p.args.len) return null;
        const a = p.args[p.i];
        p.i += 1;
        if (p.only_operands or a.len < 2 or a[0] != '-') return .{ .operand = a };
        if (std.mem.eql(u8, a, "--")) {
            p.only_operands = true;
            return p.next();
        }
        if (a[1] == '-') return p.long(a[2..]);
        p.cluster = a[1..];
        return p.shortFromCluster();
    }

    fn shortFromCluster(p: *Parser) error{Usage}!?Item {
        const c = p.cluster[0];
        p.cluster = p.cluster[1..];
        for (p.table, 0..) |o, idx| {
            if (o.short != c) continue;
            if (!o.arg) return .{ .opt = .{ .index = idx, .arg = null } };
            if (p.cluster.len > 0) { // -n5
                const v = p.cluster;
                p.cluster = "";
                return .{ .opt = .{ .index = idx, .arg = v } };
            }
            if (p.i >= p.args.len) return p.fail("option requires an argument -- '{c}'", .{c});
            p.i += 1;
            return .{ .opt = .{ .index = idx, .arg = p.args[p.i - 1] } };
        }
        return p.fail("invalid option -- '{c}'", .{c});
    }

    fn long(p: *Parser, text: []const u8) error{Usage}!?Item {
        const eq = std.mem.indexOfScalar(u8, text, '=');
        const key = if (eq) |e| text[0..e] else text;
        for (p.table, 0..) |o, idx| {
            if (o.long.len == 0 or !std.mem.eql(u8, o.long, key)) continue;
            if (!o.arg) {
                if (eq != null) return p.fail("option '--{s}' doesn't allow an argument", .{key});
                return .{ .opt = .{ .index = idx, .arg = null } };
            }
            if (eq) |e| return .{ .opt = .{ .index = idx, .arg = text[e + 1 ..] } };
            if (p.i >= p.args.len) return p.fail("option '--{s}' requires an argument", .{key});
            p.i += 1;
            return .{ .opt = .{ .index = idx, .arg = p.args[p.i - 1] } };
        }
        return p.fail("unrecognized option '--{s}'", .{key});
    }

    fn fail(p: *Parser, comptime fmt: []const u8, args: anytype) error{Usage} {
        var buf: [256]u8 = undefined;
        const msg = std.fmt.bufPrint(&buf, fmt, args) catch "usage error";
        eprint("{s}: {s}\nTry '{s} --help' for more information.\n", .{ p.name, msg, p.name });
        return error.Usage;
    }
};

/// Write a formatted message to standard error (unbuffered: one write call, so messages never interleave with output).
pub fn eprint(comptime fmt: []const u8, args: anytype) void {
    var buf: [1024]u8 = undefined;
    const s = std.fmt.bufPrint(&buf, fmt, args) catch buf[0..];
    _ = linux.write(2, s.ptr, s.len);
}

/// Leave at once with a status (flush first: see Out).
pub fn exit(status: u8) noreturn {
    linux.exit_group(status);
}

/// The message `strerror(3)` gives for the errors a utility meets (the glibc texts, which the tests compare).
pub fn strerror(err: sys.Error) []const u8 {
    return switch (err) {
        error.ENOENT => "No such file or directory",
        error.EACCES => "Permission denied",
        error.EISDIR => "Is a directory",
        error.ENOTDIR => "Not a directory",
        error.EPERM => "Operation not permitted",
        error.EIO => "Input/output error",
        error.ELOOP => "Too many levels of symbolic links",
        error.ENAMETOOLONG => "File name too long",
        error.EMFILE => "Too many open files",
        error.ENOMEM => "Cannot allocate memory",
        error.EINVAL => "Invalid argument",
        else => "Unknown error",
    };
}

/// Standard output with a 64 KiB buffer, so a utility makes one write call per 64 KiB, not one per line.
/// A closed pipe (the reader went away: `zcat big | head -1`) ends the program quietly with status 1.
pub const Out = struct {
    buf: [65536]u8 = undefined,
    len: usize = 0,

    pub fn flush(o: *Out) void {
        var off: usize = 0;
        while (off < o.len) {
            const n = sys.write(1, o.buf[off..o.len]) catch exit(1);
            off += n;
        }
        o.len = 0;
    }
    pub fn write(o: *Out, bytes: []const u8) void {
        if (bytes.len > o.buf.len - o.len) o.flush();
        if (bytes.len > o.buf.len) {
            sys.writeAll(1, bytes) catch exit(1);
            return;
        }
        @memcpy(o.buf[o.len..][0..bytes.len], bytes);
        o.len += bytes.len;
    }
    pub fn byte(o: *Out, c: u8) void {
        if (o.len == o.buf.len) o.flush();
        o.buf[o.len] = c;
        o.len += 1;
    }
    pub fn print(o: *Out, comptime fmt: []const u8, args: anytype) void {
        var b: [512]u8 = undefined;
        o.write(std.fmt.bufPrint(&b, fmt, args) catch b[0..]);
    }
};

/// Where input comes from: a file, or standard input for a lone `-` or no operand at all.
pub const Source = struct {
    fd: sys.Fd,
    is_stdin: bool,

    pub fn open(path: []const u8) sys.Error!Source {
        if (std.mem.eql(u8, path, "-")) return .{ .fd = 0, .is_stdin = true };
        var buf: [4096]u8 = undefined;
        if (path.len >= buf.len) return error.ENAMETOOLONG;
        @memcpy(buf[0..path.len], path);
        buf[path.len] = 0;
        const fd = try sys.open(buf[0..path.len :0], .{ .ACCMODE = .RDONLY, .CLOEXEC = true }, 0);
        return .{ .fd = fd, .is_stdin = false };
    }
    pub fn read(s: Source, buf: []u8) sys.Error!usize {
        while (true) return sys.read(s.fd, buf) catch |e| switch (e) {
            error.EAGAIN => continue,
            else => return e,
        };
    }
    pub fn close(s: Source) void {
        if (!s.is_stdin) sys.close(s.fd);
    }
};

/// `a.zig` style: parse a non-negative decimal number; null if it is not one.
pub fn parseCount(text: []const u8) ?u64 {
    if (text.len == 0) return null;
    return std.fmt.parseInt(u64, text, 10) catch null;
}

test "parser: clusters, attached and separate arguments, -- and operands after options" {
    const table = [_]Opt{ .{ .short = 'n', .long = "number" }, .{ .short = 'c', .long = "bytes", .arg = true } };
    var p = Parser.init("t", &table, &.{ "-nc5", "file", "--bytes=7", "--", "-n", "-c", "8" });
    const a = (try p.next()).?;
    try std.testing.expectEqual(@as(usize, 0), a.opt.index);
    const b = (try p.next()).?;
    try std.testing.expectEqualStrings("5", b.opt.arg.?);
    try std.testing.expectEqualStrings("file", (try p.next()).?.operand);
    try std.testing.expectEqualStrings("7", (try p.next()).?.opt.arg.?);
    try std.testing.expectEqualStrings("-n", (try p.next()).?.operand);
    try std.testing.expectEqualStrings("-c", (try p.next()).?.operand);
    try std.testing.expectEqualStrings("8", (try p.next()).?.operand);
    try std.testing.expect((try p.next()) == null);
}

test "a lone dash is an operand" {
    var p = Parser.init("t", &.{}, &.{"-"});
    try std.testing.expectEqualStrings("-", (try p.next()).?.operand);
}

test "parseCount" {
    try std.testing.expectEqual(@as(?u64, 12), parseCount("12"));
    try std.testing.expectEqual(@as(?u64, null), parseCount("-3"));
    try std.testing.expectEqual(@as(?u64, null), parseCount("1x"));
    try std.testing.expectEqual(@as(?u64, null), parseCount(""));
}

/// The arguments after the program's name, as plain slices.
pub fn argv(init: std.process.Init) []const []const u8 {
    const arena = init.arena.allocator();
    const full = init.minimal.args.toSlice(arena) catch exit(1);
    const out = arena.alloc([]const u8, full.len - 1) catch exit(1);
    for (full[1..], out) |s, *d| d.* = s;
    return out;
}

/// A stand-in for Out that collects what is written, so the unit tests need no file descriptors.
pub const ListOut = struct {
    list: std.ArrayList(u8) = .empty,
    gpa: std.mem.Allocator,

    pub fn write(o: *ListOut, bytes: []const u8) void {
        o.list.appendSlice(o.gpa, bytes) catch unreachable;
    }
    pub fn byte(o: *ListOut, c: u8) void {
        o.list.append(o.gpa, c) catch unreachable;
    }
    pub fn print(o: *ListOut, comptime fmt: []const u8, a: anytype) void {
        var b: [512]u8 = undefined;
        o.write(std.fmt.bufPrint(&b, fmt, a) catch b[0..]);
    }
    pub fn flush(o: *ListOut) void {
        _ = o;
    }
};
