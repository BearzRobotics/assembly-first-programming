//! sys.zig: the thin layer between the programs of Chapters 10-12 and the Linux system calls.
//! Every function is one system call (or one fixed sequence), returns a Zig error named after the errno
//! (`error.ENOENT`), and does nothing else. Zig 0.17.1: std.os.linux returns the raw `usize` of the kernel.
const std = @import("std");
const linux = std.os.linux;

pub const Fd = i32;
pub const cwd: Fd = linux.AT.FDCWD;

/// The errno values this book's programs meet. Anything else becomes error.Unexpected.
pub const Known = error{
    EPERM, ENOENT, EIO, ENXIO, EBADF, EAGAIN, ENOMEM, EACCES, EFAULT, EBUSY, EEXIST, EXDEV, ENODEV, ENOTDIR,
    EISDIR, EINVAL, ENFILE, EMFILE, ENOTTY, EFBIG, ENOSPC, ESPIPE, EROFS, ENAMETOOLONG, ENOTEMPTY, ELOOP,
    ENOSYS, EOVERFLOW, ERANGE,
};
pub const Error = Known || error{Unexpected};

/// Turn the kernel's return value into a result or an error (the kernel returns -errno in -4095..-1).
pub fn check(rc: usize) Error!usize {
    const e = linux.errno(rc);
    if (e == .SUCCESS) return rc;
    inline for (@typeInfo(Known).error_set.error_names.?) |name| {
        if (e == @field(linux.E, name[1..])) return @field(Known, name);
    }
    return error.Unexpected;
}

pub fn open(path: [:0]const u8, flags: linux.O, mode: linux.mode_t) Error!Fd {
    return @intCast(try check(linux.openat(cwd, path.ptr, flags, mode)));
}
pub fn openat(dir: Fd, path: [:0]const u8, flags: linux.O, mode: linux.mode_t) Error!Fd {
    return @intCast(try check(linux.openat(dir, path.ptr, flags, mode)));
}
pub fn close(fd: Fd) void {
    _ = linux.close(fd);
}
pub fn read(fd: Fd, buf: []u8) Error!usize {
    return check(linux.read(fd, buf.ptr, buf.len));
}
pub fn write(fd: Fd, buf: []const u8) Error!usize {
    return check(linux.write(fd, buf.ptr, buf.len));
}
pub fn pread(fd: Fd, buf: []u8, offset: u64) Error!usize {
    return check(linux.pread(fd, buf.ptr, buf.len, @intCast(offset)));
}
pub fn pwrite(fd: Fd, buf: []const u8, offset: u64) Error!usize {
    return check(linux.pwrite(fd, buf.ptr, buf.len, @intCast(offset)));
}
/// Read exactly buf.len bytes at `offset`; a short read is an error (EIO), because every caller reads whole structures.
pub fn preadAll(fd: Fd, buf: []u8, offset: u64) Error!void {
    var done: usize = 0;
    while (done < buf.len) {
        const n = try pread(fd, buf[done..], offset + done);
        if (n == 0) return error.EIO;
        done += n;
    }
}
pub fn pwriteAll(fd: Fd, buf: []const u8, offset: u64) Error!void {
    var done: usize = 0;
    while (done < buf.len) done += try pwrite(fd, buf[done..], offset + done);
}
pub fn writeAll(fd: Fd, buf: []const u8) Error!void {
    var done: usize = 0;
    while (done < buf.len) done += try write(fd, buf[done..]);
}
pub fn lseek(fd: Fd, offset: i64, whence: u32) Error!u64 {
    return check(linux.lseek(fd, offset, whence));
}
pub fn dup(fd: Fd) Error!Fd {
    return @intCast(try check(linux.dup(fd)));
}
pub fn ftruncate(fd: Fd, len: u64) Error!void {
    _ = try check(linux.ftruncate(fd, @intCast(len)));
}
pub fn fsync(fd: Fd) Error!void {
    _ = try check(linux.fsync(fd));
}
pub fn mkdir(path: [:0]const u8, mode: linux.mode_t) Error!void {
    _ = try check(linux.mkdirat(cwd, path.ptr, mode));
}
pub fn unlink(path: [:0]const u8) Error!void {
    _ = try check(linux.unlinkat(cwd, path.ptr, 0));
}
pub fn rmdir(path: [:0]const u8) Error!void {
    _ = try check(linux.unlinkat(cwd, path.ptr, linux.AT.REMOVEDIR));
}

pub const Stat = linux.Statx;
/// statx(2) without following a final symbolic link (like lstat) when `follow` is false.
pub fn statx(dir: Fd, path: [:0]const u8, follow: bool) Error!Stat {
    var st: Stat = undefined;
    const flags: u32 = if (follow) 0 else linux.AT.SYMLINK_NOFOLLOW;
    const want: linux.STATX = .{ .TYPE = true, .MODE = true, .NLINK = true, .UID = true, .GID = true, .MTIME = true, .INO = true, .SIZE = true, .BLOCKS = true };
    _ = try check(linux.statx(dir, path.ptr, flags, want, &st));
    return st;
}
pub fn fstatx(fd: Fd) Error!Stat {
    var st: Stat = undefined;
    const want: linux.STATX = .{ .TYPE = true, .MODE = true, .NLINK = true, .UID = true, .GID = true, .MTIME = true, .INO = true, .SIZE = true, .BLOCKS = true };
    _ = try check(linux.statx(fd, "", linux.AT.EMPTY_PATH, want, &st));
    return st;
}
pub fn readlink(path: [:0]const u8, buf: []u8) Error![]u8 {
    const n = try check(linux.readlinkat(cwd, path.ptr, buf.ptr, buf.len));
    return buf[0..n];
}
pub fn ioctl(fd: Fd, request: u32, arg: usize) Error!usize {
    return check(linux.ioctl(fd, request, arg));
}

/// Read a whole (small) file, for /proc and /sys, where st_size is 0 or 4096 and means nothing.
pub fn readFileAlloc(gpa: std.mem.Allocator, path: [:0]const u8, max: usize) ![]u8 {
    const fd = try open(path, .{ .ACCMODE = .RDONLY, .CLOEXEC = true }, 0);
    defer close(fd);
    var list: std.ArrayList(u8) = .empty;
    errdefer list.deinit(gpa);
    var chunk: [4096]u8 = undefined;
    while (true) {
        const n = try read(fd, &chunk);
        if (n == 0) break;
        if (list.items.len + n > max) return error.FileTooBig;
        try list.appendSlice(gpa, chunk[0..n]);
    }
    return list.toOwnedSlice(gpa);
}

/// One directory entry as getdents64(2) returns it.
pub const DirEntry = struct { ino: u64, kind: u8, name: []const u8 };
pub const DT = struct {
    pub const UNKNOWN = 0;
    pub const FIFO = 1;
    pub const CHR = 2;
    pub const DIR = 4;
    pub const BLK = 6;
    pub const REG = 8;
    pub const LNK = 10;
    pub const SOCK = 12;
};

/// Iterates a directory opened with O_DIRECTORY. The names point into `buf`, valid until the next call to next().
pub const DirIter = struct {
    fd: Fd,
    buf: [8192]u8 align(8) = undefined,
    pos: usize = 0,
    end: usize = 0,

    pub fn next(it: *DirIter) Error!?DirEntry {
        while (true) {
            if (it.pos >= it.end) {
                const n = try check(linux.getdents64(it.fd, &it.buf, it.buf.len));
                if (n == 0) return null;
                it.pos = 0;
                it.end = n;
            }
            const rec: *align(1) const linux.dirent64 = @ptrCast(&it.buf[it.pos]);
            it.pos += rec.reclen;
            const name_ptr: [*:0]const u8 = @ptrCast(&it.buf[it.pos - rec.reclen + @offsetOf(linux.dirent64, "name")]);
            const name = std.mem.span(name_ptr);
            if (std.mem.eql(u8, name, ".") or std.mem.eql(u8, name, "..")) continue;
            return .{ .ino = rec.ino, .kind = rec.type, .name = name };
        }
    }
};

pub fn openDir(path: [:0]const u8) Error!Fd {
    return open(path, .{ .ACCMODE = .RDONLY, .DIRECTORY = true, .CLOEXEC = true }, 0);
}
