//! A disk that lives in memory and can be "power-cut" at any point: the test double of every crash-consistency
//! test in this chapter. It keeps the two states a real file has: bytes the OS holds in memory (`pending`, they
//! vanish in a power cut) and bytes that reached the medium (`durable`, a successful `sync` moves everything there).
const std = @import("std");

pub const SimDisk = struct {
    alloc: std.mem.Allocator,
    durable: std.ArrayList(u8) = .empty,
    pending: std.ArrayList(u8) = .empty,
    /// when true, `sync` fails with IoError and leaves the state undetermined (like a failing disk)
    fail_sync: bool = false,
    sync_calls: u32 = 0,

    pub const Error = error{IoError};

    pub fn init(alloc: std.mem.Allocator) SimDisk {
        return .{ .alloc = alloc };
    }

    /// A disk whose medium already holds `bytes` (what a power cut left behind).
    pub fn fromImage(alloc: std.mem.Allocator, bytes: []const u8) error{OutOfMemory}!SimDisk {
        var d = init(alloc);
        errdefer d.deinit();
        try d.durable.appendSlice(alloc, bytes);
        return d;
    }

    pub fn deinit(self: *SimDisk) void {
        self.durable.deinit(self.alloc);
        self.pending.deinit(self.alloc);
    }

    pub fn readAll(self: *SimDisk, alloc: std.mem.Allocator) error{OutOfMemory}![]u8 {
        const out = try alloc.alloc(u8, self.durable.items.len + self.pending.items.len);
        @memcpy(out[0..self.durable.items.len], self.durable.items);
        @memcpy(out[self.durable.items.len..], self.pending.items);
        return out;
    }

    pub fn append(self: *SimDisk, bytes: []const u8) error{OutOfMemory}!void {
        try self.pending.appendSlice(self.alloc, bytes);
    }

    pub fn sync(self: *SimDisk) (Error || error{OutOfMemory})!void {
        self.sync_calls += 1;
        if (self.fail_sync) return error.IoError;
        try self.durable.appendSlice(self.alloc, self.pending.items);
        self.pending.clearRetainingCapacity();
    }

    pub fn truncate(self: *SimDisk, len: u64) error{}!void {
        if (len <= self.durable.items.len) {
            self.durable.shrinkRetainingCapacity(len);
            self.pending.clearRetainingCapacity();
        } else {
            self.pending.shrinkRetainingCapacity(len - self.durable.items.len);
        }
    }

    /// What the medium holds after a power cut: everything durable, plus the first `keep` pending bytes (the OS may
    /// have written some back already). With `zero_rest` the rest of the pending length is there too but reads as
    /// zeros (a file whose size was updated before its data reached the disk).
    pub fn image(self: *const SimDisk, alloc: std.mem.Allocator, keep: usize, zero_rest: bool) error{OutOfMemory}![]u8 {
        const k = @min(keep, self.pending.items.len);
        const total = self.durable.items.len + if (zero_rest) self.pending.items.len else k;
        const out = try alloc.alloc(u8, total);
        @memset(out, 0);
        @memcpy(out[0..self.durable.items.len], self.durable.items);
        @memcpy(out[self.durable.items.len..][0..k], self.pending.items[0..k]);
        return out;
    }
};
