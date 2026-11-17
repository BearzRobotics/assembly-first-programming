//! Documentation exercise. mmap(2): "For a file that is not a multiple of the page size, the remaining bytes in the partial page
//! at the end of the mapping are zeroed when mapped, and modifications to that region are not written out to the file." and
//! SIGBUS for "an attempt to access a page of the buffer that lies beyond the end of the mapped file". Verify both.
const std = @import("std");
const linux = std.os.linux;
const lib = @import("lib");
const sys = lib.sys;

pub fn main(init: std.process.Init) !void {
    var obuf: [1024]u8 = undefined;
    var ow = std.Io.File.stdout().writer(init.io, &obuf);
    const out = &ow.interface;
    defer out.flush() catch {};
    const ps = sys.pageSize();

    const path = "doc-mmap-tail.txt";
    const fd: i32 = @intCast(try sys.check(linux.openat(linux.AT.FDCWD, path, .{ .ACCMODE = .RDWR, .CREAT = true, .TRUNC = true }, 0o644)));
    defer _ = linux.unlinkat(linux.AT.FDCWD, path, 0);
    defer _ = linux.close(fd);
    try sys.writeAll(fd, "0123456789"); // 10 bytes
    const m = try sys.mmap(2 * ps, .{ .READ = true, .WRITE = true }, .{ .TYPE = .SHARED }, fd, 0); // two pages of mapping, one page of file

    var zeros = true;
    for (m[10..ps]) |b| if (b != 0) {
        zeros = false;
    };
    try out.print("the tail of the file's last page reads as zeros: {}\n", .{zeros});
    m[ps - 1] = 0x55; // inside the page, beyond the end of the file
    var st: linux.Statx = undefined;
    _ = try sys.check(linux.statx(fd, "", linux.AT.EMPTY_PATH, .{ .SIZE = true }, &st));
    try out.print("a write there does not change the file's size: {}\n", .{st.size == 10});
    try out.flush();

    const pid: i32 = @intCast(linux.fork());
    if (pid == 0) {
        // Zig's start-up code installs its own SIGBUS/SIGSEGV handler (it prints a trace and aborts): go back to the default
        _ = linux.sigaction(.BUS, &.{ .handler = .{ .handler = null }, .mask = linux.sigemptyset(), .flags = 0 }, null);
        std.mem.doNotOptimizeAway(@as(*volatile u8, &m[ps]).*); // the second page: entirely beyond the end of the file
        linux.exit_group(0);
    }
    var s: i32 = 0;
    _ = linux.wait4(pid, &s, 0, null);
    const raw: u32 = @bitCast(s);
    try out.print("reading the page beyond the end of the file kills the child with signal {d} ({s})\n", .{ @intFromEnum(linux.W.TERMSIG(raw)), @tagName(linux.W.TERMSIG(raw)) });
}
