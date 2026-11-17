//! Tests of the write-ahead-log store: every crash point of a fixed script, batching, a failing fsync, memory exhaustion.
const std = @import("std");
const wal = @import("wal.zig");
const SimDisk = @import("simdisk.zig").SimDisk;
const testing = std.testing;

const Store = wal.Store(SimDisk, true);
const StoreNoCrc = wal.Store(SimDisk, false);

const Op = struct { del: bool = false, key: []const u8, value: []const u8 = "" };

/// The script every test replays: overwrites, deletes, a delete of a missing key, a key that comes back.
pub const script = [_]Op{
    .{ .key = "alpha", .value = "one" },
    .{ .key = "beta", .value = "two" },
    .{ .key = "alpha", .value = "uno" },
    .{ .del = true, .key = "beta" },
    .{ .key = "gamma", .value = "three-three-three" },
    .{ .del = true, .key = "nothing" },
    .{ .key = "beta", .value = "again" },
    .{ .key = "delta", .value = "" },
    .{ .key = "gamma", .value = "g" },
    .{ .del = true, .key = "alpha" },
    .{ .key = "epsilon", .value = "last one" },
};

/// What a correct store holds after the first `k` operations of the script, written as "key=value;" sorted by key.
fn model(alloc: std.mem.Allocator, k: usize) ![]u8 {
    const Kv = struct { key: []const u8, value: []const u8 };
    var m: std.ArrayList(Kv) = .empty;
    defer m.deinit(alloc);
    for (script[0..k]) |op| {
        var found: ?usize = null;
        for (m.items, 0..) |kv, i| {
            if (std.mem.eql(u8, kv.key, op.key)) found = i;
        }
        if (op.del) {
            if (found) |i| _ = m.orderedRemove(i);
        } else if (found) |i| {
            m.items[i].value = op.value;
        } else try m.append(alloc, .{ .key = op.key, .value = op.value });
    }
    std.mem.sort(Kv, m.items, {}, struct {
        fn lt(_: void, a: Kv, b: Kv) bool {
            return std.mem.lessThan(u8, a.key, b.key);
        }
    }.lt);
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(alloc);
    for (m.items) |kv| try out.print(alloc, "{s}={s};", .{ kv.key, kv.value });
    return out.toOwnedSlice(alloc);
}

fn fingerprint(alloc: std.mem.Allocator, s: anytype) ![]u8 {
    const keys = try s.sortedKeys(alloc);
    defer alloc.free(keys);
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(alloc);
    for (keys) |key| try out.print(alloc, "{s}={s};", .{ key, s.get(key).? });
    return out.toOwnedSlice(alloc);
}

fn applyScript(s: anytype, from: usize, to: usize) !void {
    for (script[from..to]) |op| {
        if (op.del) try s.del(op.key) else try s.put(op.key, op.value);
    }
}

/// Run the whole script with a flush after every operation; return the log and where each record ends.
fn buildLog(alloc: std.mem.Allocator, ends: *[script.len]usize) ![]u8 {
    var disk = SimDisk.init(alloc);
    defer disk.deinit();
    var s = try Store.open(alloc, &disk, 1);
    defer s.deinit();
    for (script, 0..) |op, i| {
        if (op.del) try s.del(op.key) else try s.put(op.key, op.value);
        ends[i] = disk.durable.items.len;
    }
    return alloc.dupe(u8, disk.durable.items);
}

fn recoverFrom(comptime S: type, alloc: std.mem.Allocator, image: []const u8) ![]u8 {
    var disk = try SimDisk.fromImage(alloc, image);
    defer disk.deinit();
    var s = try S.open(alloc, &disk, 1);
    defer s.deinit();
    return fingerprint(alloc, &s);
}

fn complete(ends: *const [script.len]usize, c: usize) usize {
    var k: usize = 0;
    while (k < ends.len and ends[k] <= c) k += 1;
    return k;
}

test "power cut after every byte of the log: recovery gives exactly the complete records" {
    const a = testing.allocator;
    var ends: [script.len]usize = undefined;
    const log = try buildLog(a, &ends);
    defer a.free(log);
    var c: usize = 0;
    while (c <= log.len) : (c += 1) {
        // (a) the log simply ends after c bytes; (b) the file is full length but everything after c reads as zeros
        for ([_]bool{ false, true }) |zeros| {
            const img = try a.dupe(u8, log[0..]);
            defer a.free(img);
            const image = if (zeros) blk: {
                @memset(img[c..], 0);
                break :blk img;
            } else img[0..c];
            const got = try recoverFrom(Store, a, image);
            defer a.free(got);
            const want = try model(a, complete(&ends, c));
            defer a.free(want);
            try testing.expectEqualStrings(want, got);
        }
    }
}

test "a record whose size reached the disk but whose payload did not is caught by the checksum" {
    const a = testing.allocator;
    var ends: [script.len]usize = undefined;
    const log = try buildLog(a, &ends);
    defer a.free(log);
    var bad_without_crc: usize = 0;
    var c: usize = 0;
    while (c < log.len) : (c += 1) {
        const k = complete(&ends, c);
        const end = ends[k]; // the record that was being written when the power went
        const img = try a.dupe(u8, log[0..end]);
        defer a.free(img);
        @memset(img[c..end], 0); // header present (when c is past it), the rest of that record never arrived
        const want = try model(a, k);
        defer a.free(want);
        const with = try recoverFrom(Store, a, img);
        defer a.free(with);
        try testing.expectEqualStrings(want, with);
        const without = try recoverFrom(StoreNoCrc, a, img);
        defer a.free(without);
        if (!std.mem.eql(u8, want, without)) bad_without_crc += 1;
    }
    // the control: with the checksum switched off, at least one of those torn records is applied as if it were whole
    try testing.expect(bad_without_crc > 0);
}

test "a flipped bit in the middle of the log stops recovery at that record" {
    const a = testing.allocator;
    var ends: [script.len]usize = undefined;
    const log = try buildLog(a, &ends);
    defer a.free(log);
    const img = try a.dupe(u8, log);
    defer a.free(img);
    img[ends[4] + wal.header_len + 5] ^= 0x01; // inside the payload of record 5 (index 5)
    const want = try model(a, 5);
    defer a.free(want);
    const got = try recoverFrom(Store, a, img);
    defer a.free(got);
    try testing.expectEqualStrings(want, got); // records 0..4 survive; 5 and everything after it are cut off
}

test "batching: a power cut loses only operations that were never synced" {
    const a = testing.allocator;
    const n = script.len;
    var disk = SimDisk.init(a);
    defer disk.deinit();
    var s = try Store.open(a, &disk, 4);
    defer s.deinit();
    try applyScript(&s, 0, n);
    const synced = n / 4 * 4; // eleven operations, a flush every four: eight are on the medium
    try testing.expectEqual(@as(u32, 2), disk.sync_calls);
    try testing.expectEqual(@as(usize, n - synced), s.pending_ops);
    // the OS may have written back any prefix of the unsynced bytes
    var keep: usize = 0;
    while (keep <= disk.pending.items.len) : (keep += 1) {
        const img = try disk.image(a, keep, keep % 2 == 0);
        defer a.free(img);
        const got = try recoverFrom(Store, a, img);
        defer a.free(got);
        // never fewer than the synced operations, never more than were issued, and always a whole prefix of the script
        var ok = false;
        var k: usize = synced;
        while (k <= n) : (k += 1) {
            const want = try model(a, k);
            defer a.free(want);
            if (std.mem.eql(u8, want, got)) ok = true;
        }
        try testing.expect(ok);
    }
    // and with only the medium (keep = 0) the state is exactly the synced prefix
    const img = try disk.image(a, 0, false);
    defer a.free(img);
    const got = try recoverFrom(Store, a, img);
    defer a.free(got);
    const want = try model(a, synced);
    defer a.free(want);
    try testing.expectEqualStrings(want, got);
}

test "a failed fsync poisons the store; reopening recovers a whole prefix" {
    const a = testing.allocator;
    var disk = SimDisk.init(a);
    defer disk.deinit();
    var s = try Store.open(a, &disk, 1);
    defer s.deinit();
    try applyScript(&s, 0, 3);
    disk.fail_sync = true;
    try testing.expectError(error.IoError, s.put("zeta", "?"));
    try testing.expectError(error.StoreFailed, s.put("eta", "?")); // no more writes: what is on disk is unknown
    try testing.expectError(error.StoreFailed, s.flush());
    for ([_]bool{ false, true }) |kept| {
        const img = try disk.image(a, if (kept) 1000 else 0, false);
        defer a.free(img);
        const got = try recoverFrom(Store, a, img);
        defer a.free(got);
        const three = try model(a, 3);
        defer a.free(three);
        const with_zeta = try std.fmt.allocPrint(a, "alpha=uno;beta=two;zeta=?;", .{});
        defer a.free(with_zeta);
        try testing.expect(std.mem.eql(u8, got, three) or std.mem.eql(u8, got, with_zeta));
    }
}

test "argument checks" {
    const a = testing.allocator;
    var disk = SimDisk.init(a);
    defer disk.deinit();
    var s = try Store.open(a, &disk, 1);
    defer s.deinit();
    try testing.expectError(error.EmptyKey, s.put("", "x"));
    var long: [wal.max_key + 1]u8 = @splat('k');
    try testing.expectError(error.KeyTooLong, s.put(&long, "x"));
    try testing.expectEqual(@as(usize, 0), disk.pending.items.len);
}

fn scenario(a: std.mem.Allocator) !void {
    var disk = SimDisk.init(a);
    defer disk.deinit();
    var s = try Store.open(a, &disk, 2);
    defer s.deinit();
    try applyScript(&s, 0, 6);
    try s.flush();
}

test "memory exhaustion at every allocation: only OutOfMemory, never a leak" {
    try testing.checkAllAllocationFailures(testing.allocator, scenario, .{});
}

test "a put that runs out of memory changes nothing" {
    var fa = testing.FailingAllocator.init(testing.allocator, .{});
    const a = fa.allocator();
    var disk = SimDisk.init(testing.allocator);
    defer disk.deinit();
    var s = try Store.open(a, &disk, 1);
    defer s.deinit();
    try s.put("k1", "old value");
    try s.put("k2", "other");
    var failures: usize = 0;
    var i: usize = 0;
    while (i < 8) : (i += 1) {
        fa.fail_index = fa.alloc_index + i; // fail the i-th allocation of the next call
        s.put("k1", "new value that is longer") catch |e| {
            try testing.expect(e == error.OutOfMemory);
            failures += 1;
            try testing.expectEqualStrings("old value", s.get("k1").?);
            try testing.expectEqualStrings("other", s.get("k2").?);
            continue;
        };
        try testing.expectEqualStrings("new value that is longer", s.get("k1").?);
        fa.fail_index = std.math.maxInt(usize); // the planned failure may still lie ahead: cancel it before restoring
        try s.put("k1", "old value");
    }
    try testing.expect(failures > 0);
}
