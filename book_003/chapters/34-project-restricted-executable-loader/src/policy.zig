//! The system-call policy: a seccomp filter, which is a small program for the kernel's classic-BPF interpreter.  The kernel runs it
//! on every system call the guest makes; its verdict is "allow" or "kill the process".  The program is built here as data, and a
//! tiny interpreter in the tests evaluates it, so the policy is tested without a kernel.
const std = @import("std");
const linux = std.os.linux;

pub const Insn = extern struct { code: u16, jt: u8, jf: u8, k: u32 };

const BPF_LD_W_ABS = 0x20; // load a 32-bit word of `struct seccomp_data` into the accumulator
const BPF_JEQ_K = 0x15; // if accumulator == k, jump forward jt instructions, else jf
const BPF_RET_K = 0x06;

pub const AUDIT_ARCH_X86_64: u32 = 0xC000003E;
pub const RET_KILL_PROCESS: u32 = 0x80000000;
pub const RET_ALLOW: u32 = 0x7fff0000;

const OFF_NR = 0; // struct seccomp_data { int nr; __u32 arch; __u64 instruction_pointer; __u64 args[6]; }
const OFF_ARCH = 4;
const OFF_ARG0 = 16;

pub const Policy = enum { strict, none };

fn nr(s: linux.SYS) u32 {
    return @intCast(@intFromEnum(s));
}

/// The strict policy: read, brk, exit and exit_group are allowed; write is allowed for file descriptors 1 and 2 only; everything
/// else, and every system call made through another architecture's convention (the 32-bit `int 0x80` and the x32 ABI have
/// other numbers for other calls), kills the process.
pub fn strict(out: *[14]Insn) []const Insn {
    const KILL = 8; // positions in the program below
    const WCHECK = 9;
    const ALLOW = 13;
    // a jump from position `from` to position `to` is `to - from - 1` instructions forward
    const j = struct {
        fn to(from: u8, target: u8) u8 {
            return target - from - 1;
        }
    }.to;
    out.* = .{
        .{ .code = BPF_LD_W_ABS, .jt = 0, .jf = 0, .k = OFF_ARCH }, // 0
        .{ .code = BPF_JEQ_K, .jt = 0, .jf = j(1, KILL), .k = AUDIT_ARCH_X86_64 }, // 1
        .{ .code = BPF_LD_W_ABS, .jt = 0, .jf = 0, .k = OFF_NR }, // 2
        .{ .code = BPF_JEQ_K, .jt = j(3, ALLOW), .jf = 0, .k = nr(.read) }, // 3
        .{ .code = BPF_JEQ_K, .jt = j(4, ALLOW), .jf = 0, .k = nr(.brk) }, // 4
        .{ .code = BPF_JEQ_K, .jt = j(5, ALLOW), .jf = 0, .k = nr(.exit) }, // 5
        .{ .code = BPF_JEQ_K, .jt = j(6, ALLOW), .jf = 0, .k = nr(.exit_group) }, // 6
        .{ .code = BPF_JEQ_K, .jt = j(7, WCHECK), .jf = 0, .k = nr(.write) }, // 7: write goes to the descriptor check
        .{ .code = BPF_RET_K, .jt = 0, .jf = 0, .k = RET_KILL_PROCESS }, // 8
        .{ .code = BPF_LD_W_ABS, .jt = 0, .jf = 0, .k = OFF_ARG0 }, // 9: the first argument of write: the descriptor
        .{ .code = BPF_JEQ_K, .jt = j(10, ALLOW), .jf = 0, .k = 1 }, // 10
        .{ .code = BPF_JEQ_K, .jt = j(11, ALLOW), .jf = 0, .k = 2 }, // 11
        .{ .code = BPF_RET_K, .jt = 0, .jf = 0, .k = RET_KILL_PROCESS }, // 12
        .{ .code = BPF_RET_K, .jt = 0, .jf = 0, .k = RET_ALLOW }, // 13
    };
    return out;
}

/// The interpreter of the tests: what the kernel would answer for a system call with this architecture, number and first argument.
pub fn run(prog: []const Insn, arch: u32, number: u32, arg0: u32) u32 {
    var acc: u32 = 0;
    var pc: usize = 0;
    while (pc < prog.len) {
        const i = prog[pc];
        pc += 1;
        switch (i.code) {
            BPF_LD_W_ABS => acc = switch (i.k) {
                OFF_NR => number,
                OFF_ARCH => arch,
                OFF_ARG0 => arg0,
                else => unreachable,
            },
            BPF_JEQ_K => pc += if (acc == i.k) i.jt else i.jf,
            BPF_RET_K => return i.k,
            else => unreachable,
        }
    }
    unreachable;
}

test "strict policy: what is allowed" {
    var buf: [14]Insn = undefined;
    const p = strict(&buf);
    const A = AUDIT_ARCH_X86_64;
    try std.testing.expectEqual(RET_ALLOW, run(p, A, nr(.read), 0));
    try std.testing.expectEqual(RET_ALLOW, run(p, A, nr(.brk), 0));
    try std.testing.expectEqual(RET_ALLOW, run(p, A, nr(.exit), 3));
    try std.testing.expectEqual(RET_ALLOW, run(p, A, nr(.exit_group), 3));
    try std.testing.expectEqual(RET_ALLOW, run(p, A, nr(.write), 1));
    try std.testing.expectEqual(RET_ALLOW, run(p, A, nr(.write), 2));
}

test "strict policy: what is refused" {
    var buf: [14]Insn = undefined;
    const p = strict(&buf);
    const A = AUDIT_ARCH_X86_64;
    try std.testing.expectEqual(RET_KILL_PROCESS, run(p, A, nr(.write), 5)); // wrong descriptor
    try std.testing.expectEqual(RET_KILL_PROCESS, run(p, A, nr(.write), 0));
    try std.testing.expectEqual(RET_KILL_PROCESS, run(p, A, nr(.getpid), 0));
    try std.testing.expectEqual(RET_KILL_PROCESS, run(p, A, nr(.socket), 0));
    try std.testing.expectEqual(RET_KILL_PROCESS, run(p, A, nr(.execve), 0));
    try std.testing.expectEqual(RET_KILL_PROCESS, run(p, A, nr(.mmap), 0));
    // the same number under another architecture's convention (0x40000003 is AUDIT_ARCH_I386): refused before the number is looked at
    try std.testing.expectEqual(RET_KILL_PROCESS, run(p, 0x40000003, nr(.read), 0));
}

test "every jump stays inside the program" {
    var buf: [14]Insn = undefined;
    const p = strict(&buf);
    for (p, 0..) |i, k| {
        if (i.code == BPF_JEQ_K) {
            try std.testing.expect(k + 1 + i.jt < p.len);
            try std.testing.expect(k + 1 + i.jf < p.len);
        }
    }
    try std.testing.expectEqual(BPF_RET_K, p[p.len - 1].code); // the program ends with a verdict
}
