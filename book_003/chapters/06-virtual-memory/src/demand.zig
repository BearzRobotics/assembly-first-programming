//! demand: memory is promised first and provided on first touch; protection faults; a user-space page-fault handler; W^X.
const std = @import("std");
const linux = std.os.linux;
const lib = @import("lib");
const vm = lib.vm;
const sys = lib.sys;

var guard_page: usize = 0; // the page the SIGSEGV handler is allowed to open
var fault_addr: std.atomic.Value(usize) = .init(0);

// Runs when the CPU reports a page fault the kernel cannot resolve by itself. The kernel tells us the faulting address in
// siginfo; we open the page (mprotect is a plain system call, safe in a handler) and return: the instruction that faulted runs again.
fn onSegv(_: linux.SIG, info: *const linux.siginfo_t, _: ?*anyopaque) callconv(.c) void {
    fault_addr.store(@intFromPtr(info.fields.sigfault.addr), .monotonic);
    _ = linux.mprotect(@ptrFromInt(guard_page), sys.pageSize(), .{ .READ = true, .WRITE = true });
}

fn childDies(comptime what: []const u8, action: *const fn () void, out: *std.Io.Writer) !void {
    try out.flush();
    const pid: i32 = @intCast(linux.fork());
    if (pid == 0) {
        action();
        linux.exit_group(0);
    }
    var st: i32 = 0;
    _ = linux.wait4(pid, &st, 0, null);
    const s: u32 = @bitCast(st);
    if (linux.W.IFSIGNALED(s)) {
        try out.print("{s}: the child was killed by signal {d} ({s})\n", .{ what, @intFromEnum(linux.W.TERMSIG(s)), @tagName(linux.W.TERMSIG(s)) });
    } else try out.print("{s}: the child exited with status {d}\n", .{ what, linux.W.EXITSTATUS(s) });
}

var test_map: []align(4096) u8 = undefined;

fn writeToNoneChild() void {
    sys.mprotect(test_map[0..4096], .{}) catch {};
    test_map[0] = 1; // a write to a PROT_NONE page
}

fn jumpWithoutExecChild() void {
    test_map[0] = 0xC3; // x86-64 `ret`
    const f: *const fn () callconv(.c) void = @ptrCast(test_map.ptr);
    f(); // the page is readable and writable but not executable: the CPU refuses to fetch an instruction from it
}

fn jumpWithExecChild() void {
    test_map[0] = 0xC3;
    sys.mprotect(test_map[0..4096], .{ .READ = true, .EXEC = true }) catch linux.exit_group(9); // W^X: writable OR executable, switched in between
    const f: *const fn () callconv(.c) void = @ptrCast(test_map.ptr);
    f();
}

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    var obuf: [4096]u8 = undefined;
    var ow = std.Io.File.stdout().writer(io, &obuf);
    const out = &ow.interface;
    defer out.flush() catch {};
    const ps = sys.pageSize();

    // 1. demand paging
    const pages = 16;
    const m = try sys.mmap(pages * ps, .{ .READ = true, .WRITE = true }, .{ .TYPE = .PRIVATE, .ANONYMOUS = true }, -1, 0);
    defer sys.munmap(m);
    const base = @intFromPtr(m.ptr);
    try out.print("1. mapped {d} pages ({d} bytes); pages in memory: {d}\n", .{ pages, m.len, try vm.residentPages(base, m.len) });
    const f0 = vm.faults();
    for (0..4) |i| m[i * ps] = 1; // touch four different pages
    const f1 = vm.faults();
    try out.print("   wrote one byte in each of 4 pages: pages in memory: {d}; page faults taken: at least 4: {}\n", .{ try vm.residentPages(base, m.len), f1.minor - f0.minor >= 4 });
    try out.print("   all of them minor faults (no disk): {}\n", .{f1.major == f0.major});

    // 2. a PROT_NONE page in the middle splits one mapping into three
    var tmp: [64 * 1024]u8 = undefined;
    const before = countRegionsIn(try vm.readMaps("self", &tmp), base, base + m.len);
    try sys.mprotect(@alignCast(m[2 * ps .. 3 * ps]), .{});
    const after = countRegionsIn(try vm.readMaps("self", &tmp), base, base + m.len);
    try out.print("2. mappings covering the 16 pages: {d}; after mprotect(page 2, PROT_NONE): {d}\n", .{ before, after });
    try sys.mprotect(@alignCast(m[2 * ps .. 3 * ps]), .{ .READ = true, .WRITE = true });

    // 3. a user-space fault handler
    guard_page = base + 5 * ps;
    try sys.mprotect(@alignCast(m[5 * ps .. 6 * ps]), .{});
    const act: linux.Sigaction = .{ .handler = .{ .sigaction = onSegv }, .mask = linux.sigemptyset(), .flags = linux.SA.SIGINFO };
    _ = try sys.check(linux.sigaction(.SEGV, &act, null));
    m[5 * ps + 100] = 77; // faults, the handler opens the page, the store is retried
    const fa = fault_addr.load(.monotonic);
    try out.print("3. a write to a PROT_NONE page: the handler saw address page-base+{d} (we wrote at +100); the retried write gave {d}\n", .{ fa - guard_page, m[5 * ps + 100] });
    _ = linux.sigaction(.SEGV, &.{ .handler = .{ .handler = null }, .mask = linux.sigemptyset(), .flags = 0 }, null); // back to the default: no handler
    // (SIG_DFL is the value 0, which is what a null handler is)

    // 4. what happens with no handler, and W^X
    test_map = try sys.mmap(ps, .{ .READ = true, .WRITE = true }, .{ .TYPE = .PRIVATE, .ANONYMOUS = true }, -1, 0);
    try childDies("4. write to PROT_NONE", writeToNoneChild, out);
    try childDies("   jump into a read-write page", jumpWithoutExecChild, out);
    try childDies("   write a ret, make it read-exec, call it", jumpWithExecChild, out);
}

fn countRegionsIn(text: []const u8, lo: usize, hi: usize) usize {
    var it = vm.Maps.init(text);
    var n: usize = 0;
    while (it.next()) |r| if (r.start < hi and r.end > lo) {
        n += 1;
    };
    return n;
}
