//! Buffered output and streaming input for the utilities. Nothing here reads a whole file unless a utility asks for it
//! (sort must; cat must not).
const std = @import("std");
const sys = @import("sys.zig");

/// Buffered standard output. A failed write (ENOSPC on /dev/full, for example) is reported once and ends the program with status 1.
pub const Out = struct {
    tool: []const u8,
    fd: i32 = 1,
    buf: [65536]u8 = undefined,
    len: usize = 0,

    pub fn flush(o: *Out) void {
        if (o.len == 0) return;
        const n = o.len;
        o.len = 0;
        sys.writeAll(o.fd, o.buf[0..n]) catch {
            sys.eprint("{s}: write error: {s}\n", .{ o.tool, sys.strerror(sys.last) });
            sys.exit(1);
        };
    }

    pub fn write(o: *Out, bytes: []const u8) void {
        if (bytes.len > o.buf.len - o.len) o.flush();
        if (bytes.len >= o.buf.len) {
            sys.writeAll(o.fd, bytes) catch {
                sys.eprint("{s}: write error: {s}\n", .{ o.tool, sys.strerror(sys.last) });
                sys.exit(1);
            };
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
        var tmp: [512]u8 = undefined;
        const s = std.fmt.bufPrint(&tmp, fmt, args) catch return o.write("?");
        o.write(s);
    }
};

/// One input stream with a fixed 64 KiB buffer, so a 10 GB file costs 64 KiB.
pub const Input = struct {
    fd: i32,
    buf: *[65536]u8,
    pos: usize = 0,
    end: usize = 0,
    eof: bool = false,

    /// Make sure there is at least one unread byte; false at end of input. A read error is returned as an error.
    pub fn fill(in: *Input) error{Errno}!bool {
        if (in.pos < in.end) return true;
        if (in.eof) return false;
        in.pos = 0;
        in.end = try sys.read(in.fd, in.buf);
        if (in.end == 0) in.eof = true;
        return in.end > 0;
    }

    /// The unread bytes (call `fill` first); `consume` marks n of them as used.
    pub fn chunk(in: *const Input) []const u8 {
        return in.buf[in.pos..in.end];
    }

    pub fn consume(in: *Input, n: usize) void {
        in.pos += n;
    }

    /// Append the next line (without its newline) to `line`. Returns false at end of input with nothing read;
    /// `has_nl` says whether the line ended with a newline (the last line of a file may not).
    pub fn readLine(in: *Input, gpa: std.mem.Allocator, line: *std.ArrayList(u8), has_nl: *bool) (error{Errno} || error{OutOfMemory})!bool {
        line.clearRetainingCapacity();
        var got_any = false;
        while (try in.fill()) {
            got_any = true;
            const c = in.chunk();
            if (std.mem.indexOfScalar(u8, c, '\n')) |nl| {
                try line.appendSlice(gpa, c[0..nl]);
                in.consume(nl + 1);
                has_nl.* = true;
                return true;
            }
            try line.appendSlice(gpa, c);
            in.consume(c.len);
        }
        has_nl.* = false;
        return got_any;
    }
};

pub var shared_buf: [65536]u8 = undefined;

/// grep -s: do not print `cannot open` messages.
pub var quiet_open = false;

/// Open an operand ("-" is standard input) or print `tool: name: reason` and return null.
pub fn openOperand(tool: []const u8, name: [:0]const u8) ?Input {
    if (std.mem.eql(u8, name, "-")) return .{ .fd = 0, .buf = &shared_buf };
    const rc = sys.open(name);
    const e = sys.errno(rc);
    if (e != .SUCCESS) {
        if (quiet_open) return null;
        // head and tail word it differently from the other tools: one more thing a differential test teaches
        if (std.mem.eql(u8, tool, "head") or std.mem.eql(u8, tool, "tail"))
            sys.eprint("{s}: cannot open '{s}' for reading: {s}\n", .{ tool, name, sys.strerror(e) })
        else
            sys.eprint("{s}: {s}: {s}\n", .{ tool, name, sys.strerror(e) });
        return null;
    }
    return .{ .fd = @intCast(rc), .buf = &shared_buf };
}

pub fn closeInput(in: Input) void {
    if (in.fd != 0) sys.close(in.fd);
}

pub fn readError(tool: []const u8, name: []const u8) void {
    sys.eprint("{s}: {s}: {s}\n", .{ tool, name, sys.strerror(sys.last) });
}

/// `==> name <==` between files (head, tail): a blank line before every header but the first one printed.
pub fn header(out: *Out, name: []const u8, first: *bool) void {
    if (!first.*) out.byte('\n');
    first.* = false;
    out.print("==> {s} <==\n", .{if (std.mem.eql(u8, name, "-")) "standard input" else name});
}

/// A count argument of head/tail: `N`, `-N` (head: all but the last N), `+N` (tail: from line N).
pub const Count = struct {
    n: u64,
    sign: enum { none, minus, plus },

    pub fn parse(s: []const u8) ?Count {
        var sign: @FieldType(Count, "sign") = .none;
        var body = s;
        if (body.len > 0 and body[0] == '-') {
            sign = .minus;
            body = body[1..];
        } else if (body.len > 0 and body[0] == '+') {
            sign = .plus;
            body = body[1..];
        }
        const n = @import("cli.zig").parseCount(body) orelse return null;
        return .{ .n = n, .sign = sign };
    }
};
