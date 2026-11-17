//! cow: copy-on-write, seen from the page table. fork copies nothing; the first write to a shared page copies that page.
const std = @import("std");
const linux = std.os.linux;
const lib = @import("lib");
const vm = lib.vm;
const sys = lib.sys;

fn view(out: *std.Io.Writer, who: []const u8, step: []const u8, page: *volatile u8) !void {
    const info = try vm.pageInfo("self", @intFromPtr(page));
    try out.print("{s} {s}: value {d}, page mapped only by this process: {}\n", .{ who, step, page.*, info.exclusive() });
    try out.flush();
}

fn signalPeer(fd: i32) void {
    _ = linux.write(fd, "x", 1);
}

fn waitPeer(fd: i32) void {
    var b: [1]u8 = undefined;
    _ = linux.read(fd, &b, 1);
}

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    var obuf: [4096]u8 = undefined;
    var ow = std.Io.File.stdout().writer(io, &obuf);
    const out = &ow.interface;
    defer out.flush() catch {};

    const m = try sys.mmap(sys.pageSize(), .{ .READ = true, .WRITE = true }, .{ .TYPE = .PRIVATE, .ANONYMOUS = true }, -1, 0);
    const page: *volatile u8 = &m[0];
    page.* = 42;
    try view(out, "parent", "before fork     ", page);

    var c2p: [2]i32 = undefined; // child tells parent "I am done with this step"
    var p2c: [2]i32 = undefined; // parent tells child "go on"
    _ = try sys.check(linux.pipe2(&c2p, .{}));
    _ = try sys.check(linux.pipe2(&p2c, .{}));

    const pid: i32 = @intCast(try sys.check(linux.fork()));
    if (pid == 0) {
        try view(out, "child ", "after fork      ", page);
        signalPeer(c2p[1]);
        waitPeer(p2c[0]);
        const f0 = vm.faults();
        page.* = 99; // the first write: the kernel copies the page for the child
        const f1 = vm.faults();
        try view(out, "child ", "after its write ", page);
        try out.print("child  the write caused a page fault: {}\n", .{f1.minor > f0.minor});
        try out.flush();
        signalPeer(c2p[1]);
        waitPeer(p2c[0]);
        linux.exit_group(0);
    }
    waitPeer(c2p[0]);
    try view(out, "parent", "after fork      ", page);
    signalPeer(p2c[1]);
    waitPeer(c2p[0]);
    try view(out, "parent", "after child wrote", page);
    signalPeer(p2c[1]);
    var st: i32 = 0;
    _ = linux.wait4(pid, &st, 0, null);
}
