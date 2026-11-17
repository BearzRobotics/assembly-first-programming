//! Independent challenge: privilege separation.
//!   privsep FILE [--misbehave]
//! The parent reads FILE and sends its bytes down a pipe to a child. The child installs a seccomp allowlist (read, write, exit_group),
//! parses the bytes with the notes parser of the chapter, and answers with the number of notes. With --misbehave the child, after
//! it is sandboxed, tries to open a file: the kernel kills it, and the parent survives and says so.
//! Build: zig build-exe challenge_privsep.zig --dep notes -Mroot=challenge_privsep.zig -Mnotes=../../../chapters/26-systems-security/src/fuzznotes.zig
const std = @import("std");
const linux = std.os.linux;
const notes = @import("notes");
const SC = linux.SECCOMP;

const Insn = extern struct { code: u16, jt: u8, jf: u8, k: u32 };
const Prog = extern struct { len: u16, filter: [*]const Insn };

/// arch check, then: for each allowed call number, "if equal return ALLOW"; anything else kills the process
fn allowlist(comptime allowed: []const linux.SYS) [4 + allowed.len * 2 + 1]Insn {
    var f: [4 + allowed.len * 2 + 1]Insn = undefined;
    f[0] = .{ .code = 0x20, .jt = 0, .jf = 0, .k = 4 }; // ld [arch]
    f[1] = .{ .code = 0x15, .jt = 1, .jf = 0, .k = 0xc000003e }; // jeq x86-64
    f[2] = .{ .code = 0x06, .jt = 0, .jf = 0, .k = SC.RET.KILL_PROCESS };
    f[3] = .{ .code = 0x20, .jt = 0, .jf = 0, .k = 0 }; // ld [nr]
    for (allowed, 0..) |nr, i| {
        f[4 + 2 * i] = .{ .code = 0x15, .jt = 0, .jf = 1, .k = @intFromEnum(nr) };
        f[5 + 2 * i] = .{ .code = 0x06, .jt = 0, .jf = 0, .k = SC.RET.ALLOW };
    }
    f[f.len - 1] = .{ .code = 0x06, .jt = 0, .jf = 0, .k = SC.RET.KILL_PROCESS };
    return f;
}

fn say(fd: i32, msg: []const u8) void {
    _ = linux.write(fd, msg.ptr, msg.len);
}

fn child(in_fd: i32, out_fd: i32, misbehave: bool) noreturn {
    // everything that needs the system (memory, here) is set up BEFORE the filter: after it, mmap and brk are refused
    var arena_buf: [64 * 1024]u8 = undefined;
    var fba = std.heap.FixedBufferAllocator.init(&arena_buf);
    const gpa = fba.allocator();
    const f = comptime allowlist(&.{ .read, .write, .exit_group });
    _ = linux.prctl(@intFromEnum(linux.PR.SET_NO_NEW_PRIVS), 1, 0, 0, 0);
    const prog = Prog{ .len = f.len, .filter = &f };
    if (linux.errno(linux.seccomp(SC.SET_MODE_FILTER, 0, &prog)) != .SUCCESS) linux.exit_group(4);

    if (misbehave) { // a "compromised" parser: this call is not on the list
        _ = linux.open("/etc/passwd", .{ .ACCMODE = .RDONLY }, 0);
        say(out_fd, "the child opened a file (the sandbox did not work)\n");
        linux.exit_group(5);
    }
    var data: [8192]u8 = undefined;
    var got: usize = 0;
    while (got < data.len) {
        const n = linux.read(in_fd, data[got..].ptr, data.len - got);
        if (linux.errno(n) != .SUCCESS or n == 0) break;
        got += n;
    }
    var list: std.ArrayList(notes.Note) = .empty;
    var msg: [64]u8 = undefined;
    if (notes.parseV2(data[0..got], &list, gpa)) |_| {
        say(out_fd, std.fmt.bufPrint(&msg, "notes: {d}\n", .{list.items.len}) catch "?\n");
    } else |e| {
        say(out_fd, std.fmt.bufPrint(&msg, "rejected: {s}\n", .{@errorName(e)}) catch "?\n");
    }
    linux.exit_group(0);
}

pub fn main(init: std.process.Init) !void {
    const gpa = init.arena.allocator();
    const io = init.io;
    var args = init.minimal.args.iterate();
    _ = args.next();
    const path = args.next() orelse return error.Usage;
    const misbehave = if (args.next()) |a| std.mem.eql(u8, a, "--misbehave") else false;
    const bytes = try std.Io.Dir.cwd().readFileAlloc(io, path, gpa, .limited(8192));

    var to_child: [2]i32 = undefined;
    var from_child: [2]i32 = undefined;
    _ = linux.pipe2(&to_child, .{});
    _ = linux.pipe2(&from_child, .{});
    const pid = linux.fork();
    if (pid == 0) {
        _ = linux.close(to_child[1]);
        _ = linux.close(from_child[0]);
        child(to_child[0], from_child[1], misbehave);
    }
    _ = linux.close(to_child[0]);
    _ = linux.close(from_child[1]);
    say(to_child[1], bytes);
    _ = linux.close(to_child[1]);
    var reply: [128]u8 = undefined;
    const n = linux.read(from_child[0], &reply, reply.len);
    var status: i32 = 0;
    _ = linux.wait4(@intCast(pid), &status, 0, null);
    const st: u32 = @bitCast(status);
    var obuf: [256]u8 = undefined;
    var w = std.Io.File.stdout().writer(io, &obuf);
    if (linux.W.IFSIGNALED(st)) {
        const sig: u32 = @intFromEnum(linux.W.TERMSIG(st));
        try w.interface.print("parent: the child was killed by signal {d} ({s}); the parent is still running\n", .{ sig, if (sig == 31) "SIGSYS" else "other" });
    } else {
        try w.interface.print("parent: the child answered: {s}", .{reply[0..if (linux.errno(n) == .SUCCESS) n else 0]});
    }
    try w.interface.flush();
}
