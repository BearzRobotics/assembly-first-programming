//! A key-value store whose only durable state is a write-ahead log.
//!
//! Record on disk (all integers little-endian):
//!
//!     +----------+----------+------+----------+-----+-------+
//!     | len: u32 | crc: u32 | kind | klen:u16 | key | value |
//!     +----------+----------+------+----------+-----+-------+
//!                 \_________________ payload (len bytes) ___/
//!
//! `crc` is the CRC-32 of the payload. `kind` is 1 (put) or 2 (delete). A payload is at least 3 bytes, so an all-zero
//! header can never be a valid record (see section 27.5: a file that grew but whose data never arrived reads as zeros).
//!
//! The store is generic over a `File` (a real file or a simulated disk, see `simdisk.zig`) so that every failure
//! can be injected in a test. `File` must provide:
//!     pub const Error = error{...};
//!     fn readAll(self: *File, alloc: std.mem.Allocator) (File.Error || error{OutOfMemory})![]u8
//!     fn append(self: *File, bytes: []const u8) File.Error!void     // hand bytes to the OS
//!     fn sync(self: *File) File.Error!void                          // make everything appended so far durable
//!     fn truncate(self: *File, len: u64) File.Error!void
const std = @import("std");

pub const header_len = 8;
pub const max_key = 255;
pub const max_value = 1 << 16;
const kind_put: u8 = 1;
const kind_del: u8 = 2;

pub const Reason = enum { clean, torn_header, torn_payload, bad_length, bad_crc, bad_record };

pub const Report = struct {
    records: usize = 0,
    kept_bytes: u64 = 0,
    truncated_bytes: u64 = 0,
    reason: Reason = .clean,
};

pub fn Store(comptime File: type, comptime verify_crc: bool) type {
    return struct {
        const Self = @This();

        pub const Error = File.Error || error{ OutOfMemory, KeyTooLong, ValueTooLong, EmptyKey, StoreFailed };

        alloc: std.mem.Allocator,
        file: *File,
        map: std.StringHashMapUnmanaged([]u8) = .empty,
        pending: std.ArrayList(u8) = .empty,
        pending_ops: u32 = 0,
        commit_every: u32,
        poisoned: bool = false,
        report: Report = .{},

        /// Open the store: read the log, apply every intact record, and cut off the damaged tail (if any).
        pub fn open(alloc: std.mem.Allocator, file: *File, commit_every: u32) Error!Self {
            var self: Self = .{ .alloc = alloc, .file = file, .commit_every = @max(commit_every, 1) };
            errdefer self.deinit();
            const data = try file.readAll(alloc);
            defer alloc.free(data);
            var off: usize = 0;
            var reason: Reason = .clean;
            while (off < data.len) {
                if (data.len - off < header_len) {
                    reason = .torn_header;
                    break;
                }
                const len = std.mem.readInt(u32, data[off..][0..4], .little);
                const crc = std.mem.readInt(u32, data[off + 4 ..][0..4], .little);
                if (len < 3 or len > 3 + max_key + max_value) {
                    reason = .bad_length;
                    break;
                }
                if (data.len - off - header_len < len) {
                    reason = .torn_payload;
                    break;
                }
                const payload = data[off + header_len ..][0..len];
                if (verify_crc and std.hash.Crc32.hash(payload) != crc) {
                    reason = .bad_crc;
                    break;
                }
                const kind = payload[0];
                const klen = std.mem.readInt(u16, payload[1..3], .little);
                if (3 + klen > payload.len or klen == 0 or (kind != kind_put and kind != kind_del)) {
                    reason = .bad_record;
                    break;
                }
                try self.applyMem(kind, payload[3..][0..klen], payload[3 + klen ..]);
                self.report.records += 1;
                off += header_len + len;
            }
            self.report.kept_bytes = off;
            self.report.truncated_bytes = data.len - off;
            self.report.reason = reason;
            if (off < data.len) {
                try file.truncate(off);
                try file.sync();
            }
            return self;
        }

        pub fn deinit(self: *Self) void {
            var it = self.map.iterator();
            while (it.next()) |e| {
                self.alloc.free(e.key_ptr.*);
                self.alloc.free(e.value_ptr.*);
            }
            self.map.deinit(self.alloc);
            self.pending.deinit(self.alloc);
        }

        pub fn get(self: *const Self, key: []const u8) ?[]const u8 {
            return self.map.get(key);
        }

        pub fn put(self: *Self, key: []const u8, value: []const u8) Error!void {
            try self.mutate(kind_put, key, value);
        }

        pub fn del(self: *Self, key: []const u8) Error!void {
            try self.mutate(kind_del, key, "");
        }

        /// Hand the buffered records to the file and make them durable. After an error the store is poisoned.
        pub fn flush(self: *Self) Error!void {
            if (self.poisoned) return error.StoreFailed;
            if (self.pending.items.len == 0) return;
            errdefer self.poisoned = true;
            try self.file.append(self.pending.items);
            try self.file.sync();
            self.pending.clearRetainingCapacity();
            self.pending_ops = 0;
        }

        fn mutate(self: *Self, kind: u8, key: []const u8, value: []const u8) Error!void {
            if (self.poisoned) return error.StoreFailed;
            if (key.len == 0) return error.EmptyKey;
            if (key.len > max_key) return error.KeyTooLong;
            if (value.len > max_value) return error.ValueTooLong;
            // 1. everything that can fail for lack of memory happens first and changes nothing
            const rec_len = header_len + 3 + key.len + value.len;
            try self.pending.ensureUnusedCapacity(self.alloc, rec_len);
            try self.applyMem(kind, key, value); // 2. all-or-nothing in memory
            // 3. from here on nothing can fail until the flush: the record goes into memory we already reserved
            const start = self.pending.items.len;
            self.pending.items.len += rec_len;
            const rec = self.pending.items[start..];
            std.mem.writeInt(u32, rec[0..4], @intCast(rec_len - header_len), .little);
            rec[8] = kind;
            std.mem.writeInt(u16, rec[9..11], @intCast(key.len), .little);
            @memcpy(rec[11..][0..key.len], key);
            @memcpy(rec[11 + key.len ..][0..value.len], value);
            std.mem.writeInt(u32, rec[4..8], std.hash.Crc32.hash(rec[header_len..]), .little);
            self.pending_ops += 1;
            if (self.pending_ops >= self.commit_every) try self.flush();
        }

        /// Apply one operation to the in-memory map. Either it all happens or (on OutOfMemory) nothing does.
        fn applyMem(self: *Self, kind: u8, key: []const u8, value: []const u8) error{OutOfMemory}!void {
            if (kind == kind_del) {
                if (self.map.fetchRemove(key)) |kv| {
                    self.alloc.free(kv.key);
                    self.alloc.free(kv.value);
                }
                return;
            }
            try self.map.ensureUnusedCapacity(self.alloc, 1);
            const v = try self.alloc.dupe(u8, value);
            errdefer self.alloc.free(v);
            if (self.map.getPtr(key)) |slot| {
                self.alloc.free(slot.*);
                slot.* = v;
                return;
            }
            const k = try self.alloc.dupe(u8, key);
            self.map.putAssumeCapacity(k, v);
        }

        /// The keys in sorted order (the caller frees the slice, not the keys).
        pub fn sortedKeys(self: *const Self, alloc: std.mem.Allocator) error{OutOfMemory}![][]const u8 {
            var keys = try alloc.alloc([]const u8, self.map.count());
            var i: usize = 0;
            var it = self.map.keyIterator();
            while (it.next()) |k| : (i += 1) keys[i] = k.*;
            std.mem.sort([]const u8, keys, {}, struct {
                fn lt(_: void, a: []const u8, b: []const u8) bool {
                    return std.mem.lessThan(u8, a, b);
                }
            }.lt);
            return keys;
        }
    };
}
