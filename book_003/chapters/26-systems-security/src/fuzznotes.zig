//! fuzznotes: a parser with a bug, and the random-input test that finds it.
//! Format: a count byte, then that many records, each a length byte and that many bytes.
//!   fuzznotes v1|v2 N      feed N random mutations of valid inputs to that parser, check each result
//!   fuzznotes v1|v2 --hex HEX     parse one input
//! Before every parse the input is written to standard error as `case I HEX`: when the program dies, the last line is the culprit.
const std = @import("std");
const linux = std.os.linux;

pub const Note = []const u8;

/// version 1: the author forgot that the length byte is a promise the input may not keep
pub fn parseV1(data: []const u8, out: *std.ArrayList(Note), gpa: std.mem.Allocator) !void {
    if (data.len < 1) return error.Truncated;
    const count = data[0];
    var pos: usize = 1;
    for (0..count) |_| {
        if (pos >= data.len) return error.Truncated;
        const len = data[pos];
        pos += 1;
        try out.append(gpa, data[pos .. pos + len]); // BUG: never checks that pos + len <= data.len
        pos += len;
    }
}

/// version 2: every promise is checked before it is relied on, and trailing bytes are an error
pub fn parseV2(data: []const u8, out: *std.ArrayList(Note), gpa: std.mem.Allocator) !void {
    if (data.len < 1) return error.Truncated;
    const count = data[0];
    var pos: usize = 1;
    for (0..count) |_| {
        if (pos >= data.len) return error.Truncated;
        const len: usize = data[pos];
        pos += 1;
        if (len > data.len - pos) return error.Truncated;
        try out.append(gpa, data[pos .. pos + len]);
        pos += len;
    }
    if (pos != data.len) return error.TrailingBytes;
}

fn encode(notes: []const Note, gpa: std.mem.Allocator) ![]u8 {
    var b: std.ArrayList(u8) = .empty;
    try b.append(gpa, @intCast(notes.len));
    for (notes) |n| {
        try b.append(gpa, @intCast(n.len));
        try b.appendSlice(gpa, n);
    }
    return b.toOwnedSlice(gpa);
}

fn hex(gpa: std.mem.Allocator, bytes: []const u8) ![]u8 {
    return std.fmt.allocPrint(gpa, "{x}", .{bytes});
}

fn err(msg: []const u8) void {
    _ = linux.write(2, msg.ptr, msg.len);
}

pub fn main(init: std.process.Init) !void {
    const gpa0 = init.gpa;
    var arena = std.heap.ArenaAllocator.init(gpa0);
    defer arena.deinit();
    const io = init.io;
    var args = init.minimal.args.iterate();
    _ = args.next();
    const version = args.next() orelse return error.Usage;
    const arg = args.next() orelse return error.Usage;
    const v1 = std.mem.eql(u8, version, "v1");
    var obuf: [512]u8 = undefined;
    var w = std.Io.File.stdout().writer(io, &obuf);
    const out = &w.interface;

    if (std.mem.eql(u8, arg, "--hex")) {
        const a = arena.allocator();
        const text = args.next() orelse "";
        const bytes = try a.alloc(u8, text.len / 2);
        _ = try std.fmt.hexToBytes(bytes, text);
        var notes: std.ArrayList(Note) = .empty;
        (if (v1) parseV1(bytes, &notes, a) else parseV2(bytes, &notes, a)) catch |e| {
            try out.print("error: {s}\n", .{@errorName(e)});
            try out.flush();
            return;
        };
        try out.print("{d} notes\n", .{notes.items.len});
        try out.flush();
        return;
    }

    const n = try std.fmt.parseInt(usize, arg, 10);
    var prng = std.Random.DefaultPrng.init(20240611);
    const rnd = prng.random();
    var parsed_ok: usize = 0;
    var rejected: usize = 0;
    var round_trips: usize = 0;
    var mismatches: usize = 0;
    for (0..n) |i| {
        _ = arena.reset(.retain_capacity);
        const a = arena.allocator();
        // a valid input: 0 to 5 notes of 0 to 12 bytes
        const nn = rnd.uintLessThan(usize, 6);
        const notes = try a.alloc(Note, nn);
        for (notes) |*note| {
            const s = try a.alloc(u8, rnd.uintLessThan(usize, 13));
            rnd.bytes(s);
            note.* = s;
        }
        var input = try encode(notes, a);
        // mutate: nothing, flip a byte, truncate, append, or set a byte to anything
        switch (rnd.uintLessThan(u8, 5)) {
            0 => {},
            1 => if (input.len > 0) {
                input[rnd.uintLessThan(usize, input.len)] ^= @as(u8, 1) << rnd.int(u3);
            },
            2 => input = input[0..rnd.uintLessThan(usize, input.len + 1)],
            3 => input = try std.mem.concat(a, u8, &.{ input, &[_]u8{rnd.int(u8)} }),
            else => if (input.len > 0) {
                input[rnd.uintLessThan(usize, input.len)] = rnd.int(u8);
            },
        }
        const line = try std.fmt.allocPrint(a, "case {d} {s}\n", .{ i, try hex(a, input) });
        err(line);
        var got: std.ArrayList(Note) = .empty;
        (if (v1) parseV1(input, &got, a) else parseV2(input, &got, a)) catch {
            rejected += 1;
            continue;
        };
        parsed_ok += 1;
        // the property: an input that parses, parses to notes that encode back to exactly the input
        const again = try encode(got.items, a);
        if (std.mem.eql(u8, again, input)) round_trips += 1 else {
            mismatches += 1;
            if (mismatches <= 2) {
                try out.print("round trip differs on case {d}: parsed, but the notes do not encode back to the input\n", .{i});
                try out.flush();
            }
        }
    }
    try out.print("{s}: {d} cases, {d} parsed and round-tripped, {d} parsed but did not round-trip, {d} rejected with an error, 0 crashes\n", .{ version, n, round_trips, mismatches, rejected });
    try out.flush();
}
