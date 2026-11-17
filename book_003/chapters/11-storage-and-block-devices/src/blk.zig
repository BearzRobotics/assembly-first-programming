//! blk.zig: a "block device" as a program sees it: an array of 512-byte sectors addressed by number (LBA).
//! The same code works on a regular file (a disk image) and on a real block device node: both answer pread/pwrite.
//! It counts the calls it makes, so the labs can show what an operation costs in I/O requests.
const std = @import("std");
const sys = @import("sys");
const linux = std.os.linux;

pub const sector_size = 512;

pub const Dev = struct {
    fd: sys.Fd,
    sectors: u64,
    reads: u64 = 0,
    writes: u64 = 0,

    pub fn open(path: [:0]const u8, writable: bool) !Dev {
        const fd = try sys.open(path, .{ .ACCMODE = if (writable) .RDWR else .RDONLY, .CLOEXEC = true }, 0);
        errdefer sys.close(fd);
        return .{ .fd = fd, .sectors = try sizeInSectors(fd) };
    }
    pub fn close(d: *Dev) void {
        sys.close(d.fd);
    }
    /// Read `buf.len / 512` sectors starting at `lba`. buf.len must be a multiple of the sector size.
    pub fn read(d: *Dev, lba: u64, buf: []u8) !void {
        std.debug.assert(buf.len % sector_size == 0);
        if (lba + buf.len / sector_size > d.sectors) return error.EINVAL;
        try sys.preadAll(d.fd, buf, lba * sector_size);
        d.reads += 1;
    }
    pub fn write(d: *Dev, lba: u64, buf: []const u8) !void {
        std.debug.assert(buf.len % sector_size == 0);
        if (lba + buf.len / sector_size > d.sectors) return error.EINVAL;
        try sys.pwriteAll(d.fd, buf, lba * sector_size);
        d.writes += 1;
    }
};

/// Linux ioctl numbers for block devices (include/uapi/linux/fs.h): _IO(0x12, n) and _IOR(0x12, n, size_t).
pub const BLKSSZGET: u32 = 0x1268; // logical sector size, an int
pub const BLKPBSZGET: u32 = 0x127b; // physical sector size, an unsigned int
pub const BLKGETSIZE64: u32 = 0x80081272; // size in bytes, a u64

/// Size of a regular file or block device, in 512-byte sectors (rounded down).
pub fn sizeInSectors(fd: sys.Fd) !u64 {
    const st = try sys.fstatx(fd);
    if (st.mode & linux.S.IFMT == linux.S.IFBLK) {
        var bytes: u64 = 0;
        _ = try sys.ioctl(fd, BLKGETSIZE64, @intFromPtr(&bytes));
        return bytes / sector_size;
    }
    return st.size / sector_size;
}
