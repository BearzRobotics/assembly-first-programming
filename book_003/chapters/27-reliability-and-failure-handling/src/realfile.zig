//! The real file backend for the store: plain system calls, plus an optional simulated power cut
//! (`crash_after`: after that many bytes have been handed to the OS in this run, write only the part
//! that fits and stop the process on the spot, as if the power went out in the middle of a write).
const std = @import("std");
const linux = std.os.linux;
const sys = @import("sys.zig");

pub const RealFile = struct {
    fd: sys.Fd,
    crash_after: ?u64 = null,
    appended: u64 = 0,
    sync_calls: u32 = 0,

    pub const Error = sys.Error;

    pub fn open(path: [:0]const u8) sys.Error!RealFile {
        const fd = try sys.open(path, .{ .ACCMODE = .RDWR, .CREAT = true, .CLOEXEC = true }, 0o644);
        return .{ .fd = fd };
    }

    pub fn close(self: *RealFile) void {
        sys.close(self.fd);
    }

    pub fn readAll(self: *RealFile, alloc: std.mem.Allocator) (sys.Error || error{OutOfMemory})![]u8 {
        const size = try sys.fileSize(self.fd);
        const buf = try alloc.alloc(u8, size);
        errdefer alloc.free(buf);
        var got: usize = 0;
        while (got < buf.len) {
            const n = sys.pread(self.fd, buf[got..], got) catch |e| switch (e) {
                error.Interrupted => continue,
                else => return e,
            };
            if (n == 0) break; // the file shrank under us
            got += n;
        }
        return buf[0..got];
    }

    /// Append at the end of the file. (The file is opened without O_APPEND, so position at the end first.)
    pub fn append(self: *RealFile, bytes: []const u8) sys.Error!void {
        var chunk = bytes;
        var cut = false;
        if (self.crash_after) |limit| {
            const room = limit -| self.appended;
            if (chunk.len >= room) {
                chunk = chunk[0..@intCast(room)];
                cut = true;
            }
        }
        _ = linux.lseek(self.fd, 0, linux.SEEK.END);
        try sys.writeAll(self.fd, chunk);
        self.appended += chunk.len;
        if (cut) linux.exit_group(99); // the "power cut": no flush, no cleanup, no goodbye
    }

    pub fn sync(self: *RealFile) sys.Error!void {
        self.sync_calls += 1;
        try sys.fsync(self.fd);
    }

    pub fn truncate(self: *RealFile, len: u64) sys.Error!void {
        try sys.ftruncate(self.fd, len);
    }
};
