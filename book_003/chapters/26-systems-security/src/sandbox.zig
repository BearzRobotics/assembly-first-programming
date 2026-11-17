//! sandbox: install a seccomp-bpf filter on this process, then try system calls.
//!   sandbox list              print the filter, instruction by instruction
//!   sandbox kill|errno|trap   install it; after that only write(2) and exit_group(2) are allowed.
//!                             `kill`: any other call ends the process (SIGSYS).  `errno`: it fails with EPERM.  `trap`: SIGSYS is delivered.
//! A seccomp filter is a classic-BPF program run by the kernel on every system call; it sees the call number and the arguments, never memory.
const std = @import("std");
const linux = std.os.linux;
const SC = linux.SECCOMP;

/// struct sock_filter: one classic-BPF instruction (8 bytes)
const Insn = extern struct { code: u16, jt: u8, jf: u8, k: u32 };
const Prog = extern struct { len: u16, filter: [*]const Insn };

// classic BPF opcodes: instruction class | size or operation | source
const LD_W_ABS = 0x20; // load the 32-bit word at offset k of the seccomp_data
const JEQ_K = 0x15; // if A == k jump jt else jf
const RET_K = 0x06;
const AUDIT_ARCH_X86_64 = 0xc000003e;
const OFF_NR = 0; // offsetof(struct seccomp_data, nr)
const OFF_ARCH = 4;

const allowed = [_]u32{ @intFromEnum(linux.SYS.write), @intFromEnum(linux.SYS.exit_group) };

fn stmt(code: u16, k: u32) Insn {
    return .{ .code = code, .jt = 0, .jf = 0, .k = k };
}
fn jump(k: u32, jt: u8, jf: u8) Insn {
    return .{ .code = JEQ_K, .jt = jt, .jf = jf, .k = k };
}

/// built at compile time: check the architecture, then a list of allowed numbers, then the default action
fn filter(comptime default: u32) [4 + allowed.len * 2 + 1]Insn {
    var f: [4 + allowed.len * 2 + 1]Insn = undefined;
    var i: usize = 0;
    f[i] = stmt(LD_W_ABS, OFF_ARCH);
    i += 1;
    f[i] = jump(AUDIT_ARCH_X86_64, 1, 0); // right architecture: skip the next instruction
    i += 1;
    f[i] = stmt(RET_K, SC.RET.KILL_PROCESS); // wrong architecture (a 32-bit call on a 64-bit kernel): never allowed
    i += 1;
    f[i] = stmt(LD_W_ABS, OFF_NR);
    i += 1;
    for (allowed) |nr| {
        f[i] = jump(nr, 0, 1); // equal: fall through to ALLOW, else skip it
        i += 1;
        f[i] = stmt(RET_K, SC.RET.ALLOW);
        i += 1;
    }
    f[i] = stmt(RET_K, default);
    return f;
}

fn say(msg: []const u8) void {
    _ = linux.write(1, msg.ptr, msg.len);
}

fn sayNum(prefix: []const u8, v: isize) void {
    var b: [64]u8 = undefined;
    const s = std.fmt.bufPrint(&b, "{s}{d}\n", .{ prefix, v }) catch return;
    say(s);
}

fn listing(f: []const Insn) void {
    for (f, 0..) |ins, n| {
        var b: [96]u8 = undefined;
        const txt = switch (ins.code) {
            LD_W_ABS => std.fmt.bufPrint(&b, "{d:>2}: ld   [{d}]    ; {s}\n", .{ n, ins.k, if (ins.k == OFF_ARCH) "the architecture" else "the system call number" }),
            JEQ_K => std.fmt.bufPrint(&b, "{d:>2}: jeq  #0x{x}, jt +{d}, jf +{d}\n", .{ n, ins.k, ins.jt, ins.jf }),
            else => std.fmt.bufPrint(&b, "{d:>2}: ret  #0x{x:0>8}   ; {s}\n", .{ n, ins.k, actionName(ins.k) }),
        } catch return;
        say(txt);
    }
}

fn actionName(k: u32) []const u8 {
    return switch (k & SC.RET.ACTION_FULL) {
        SC.RET.ALLOW => "ALLOW",
        SC.RET.KILL_PROCESS => "KILL_PROCESS",
        SC.RET.ERRNO => "ERRNO",
        SC.RET.TRAP => "TRAP",
        else => "other",
    };
}

pub fn main(init: std.process.Init) !void {
    var args = init.minimal.args.iterate();
    _ = args.next();
    const mode = args.next() orelse "list";
    const f_kill = comptime filter(SC.RET.KILL_PROCESS);
    const f_errno = comptime filter(SC.RET.ERRNO | 1); // 1 = EPERM
    const f_trap = comptime filter(SC.RET.TRAP);

    const f: []const Insn = if (std.mem.eql(u8, mode, "kill")) &f_kill else if (std.mem.eql(u8, mode, "errno")) &f_errno else if (std.mem.eql(u8, mode, "trap")) &f_trap else &f_errno;
    if (std.mem.eql(u8, mode, "list")) {
        listing(f);
        return;
    }
    // 1. without this, only a privileged process may install a filter; with it, the process can never gain privileges through exec
    if (linux.errno(linux.prctl(@intFromEnum(linux.PR.SET_NO_NEW_PRIVS), 1, 0, 0, 0)) != .SUCCESS) std.process.exit(3);
    // 2. install: from now on every system call goes through the filter, and there is no way to take it off
    const prog = Prog{ .len = @intCast(f.len), .filter = f.ptr };
    const rc = linux.seccomp(SC.SET_MODE_FILTER, 0, &prog);
    if (linux.errno(rc) != .SUCCESS) std.process.exit(4);

    say("inside the sandbox: write works\n");
    const pid: isize = @bitCast(linux.syscall0(.getpid));
    sayNum("getpid() returned ", pid); // not allowed: kill/trap end here, errno returns -EPERM
    const fd: isize = @bitCast(linux.open("/etc/hostname", .{ .ACCMODE = .RDONLY }, 0));
    sayNum("open() returned ", fd);
    say("still alive\n");
    linux.exit_group(0);
}
