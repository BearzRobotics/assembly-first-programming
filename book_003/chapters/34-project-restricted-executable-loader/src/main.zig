//! rload: a restricted loader.  It runs a small, well-defined subset of ELF programs in a child process with resource limits and
//! a system-call filter, and refuses everything else with a named reason.  Usage and exit statuses: section 34.2 of the chapter.
const std = @import("std");
const linux = std.os.linux;
const config = @import("config");
const elf = @import("elf.zig");
const policy = @import("policy.zig");
const launch = @import("launch.zig");

fn eprint(comptime fmt: []const u8, args: anytype) void {
    var buf: [512]u8 = undefined;
    const s = std.fmt.bufPrint(&buf, fmt, args) catch return;
    _ = linux.write(2, s.ptr, s.len);
}
fn oprint(comptime fmt: []const u8, args: anytype) void {
    var buf: [512]u8 = undefined;
    const s = std.fmt.bufPrint(&buf, fmt, args) catch return;
    _ = linux.write(1, s.ptr, s.len);
}

const usage =
    \\usage: rload [--explain] [--policy=strict|none] [--cpu=SECONDS] [--mem=MIB] FILE [ARG...]
    \\       rload --dump-policy
    \\
;

fn signame(sig: u32) []const u8 {
    return switch (sig) {
        4 => "SIGILL",
        6 => "SIGABRT",
        7 => "SIGBUS",
        8 => "SIGFPE",
        9 => "SIGKILL",
        11 => "SIGSEGV",
        13 => "SIGPIPE",
        14 => "SIGALRM",
        15 => "SIGTERM",
        24 => "SIGXCPU",
        25 => "SIGXFSZ",
        31 => "SIGSYS",
        else => "a signal",
    };
}

fn why(sig: u32) []const u8 {
    return switch (sig) {
        31 => "a system call that the policy does not allow",
        24 => "the CPU-time limit was reached",
        9 => "killed (the hard CPU-time limit, or the memory limit)",
        11 => "an invalid memory access",
        4 => "an illegal instruction",
        else => "",
    };
}

fn parse_u64(s: []const u8) ?u64 {
    return std.fmt.parseInt(u64, s, 10) catch null;
}

pub fn main(init: std.process.Init) u8 {
    var it = init.minimal.args.iterate();
    _ = it.next();
    var explain_only = false;
    var limits = launch.Limits{ .cpu_seconds = 5, .mem_mib = 256, .policy = .strict };
    var file: ?[:0]const u8 = null;
    var gargs: [64][*:0]const u8 = undefined;
    var ng: usize = 0;
    while (it.next()) |a| {
        if (file != null) { // everything after the file name belongs to the guest
            if (ng == gargs.len - 1) {
                eprint("rload: too many arguments for the guest (at most 62)\n", .{});
                return 2;
            }
            gargs[ng + 1] = a.ptr;
            ng += 1;
        } else if (std.mem.eql(u8, a, "--explain")) {
            explain_only = true;
        } else if (std.mem.eql(u8, a, "--dump-policy")) {
            var buf: [14]policy.Insn = undefined;
            for (policy.strict(&buf), 0..) |i, k| oprint("{d:0>2}: code=0x{x:0>2} jt={d} jf={d} k=0x{x}\n", .{ k, i.code, i.jt, i.jf, i.k });
            return 0;
        } else if (std.mem.startsWith(u8, a, "--policy=")) {
            const v = a["--policy=".len..];
            if (std.mem.eql(u8, v, "strict")) limits.policy = .strict else if (std.mem.eql(u8, v, "none")) limits.policy = .none else {
                eprint("rload: unknown policy '{s}'\n{s}", .{ v, usage });
                return 2;
            }
        } else if (std.mem.startsWith(u8, a, "--cpu=")) {
            limits.cpu_seconds = @intCast(parse_u64(a["--cpu=".len..]) orelse 0);
            if (limits.cpu_seconds == 0) {
                eprint("rload: --cpu needs a whole number of seconds, at least 1\n", .{});
                return 2;
            }
        } else if (std.mem.startsWith(u8, a, "--mem=")) {
            limits.mem_mib = parse_u64(a["--mem=".len..]) orelse 0;
            if (limits.mem_mib == 0) {
                eprint("rload: --mem needs a whole number of MiB, at least 1\n", .{});
                return 2;
            }
        } else if (a.len > 1 and a[0] == '-') {
            eprint("rload: unknown option '{s}'\n{s}", .{ a, usage });
            return 2;
        } else {
            file = a;
            gargs[0] = a.ptr;
        }
    }
    const path = file orelse {
        eprint("{s}", .{usage});
        return 2;
    };

    // read the file: map it, read-only, whole
    const fd_rc = linux.open(path.ptr, .{ .ACCMODE = .RDONLY }, 0);
    if (linux.errno(fd_rc) != .SUCCESS) {
        eprint("rload: cannot open {s}: {s}\n", .{ path, @tagName(linux.errno(fd_rc)) });
        return 5;
    }
    const fd: i32 = @intCast(fd_rc);
    const size = linux.lseek(fd, 0, linux.SEEK.END);
    if (size > elf.MAX_FILE) {
        eprint("rload: refused: E_SIZE: {s}\n", .{elf.explain(.E_SIZE)});
        return 3;
    }
    var bytes: []const u8 = &.{};
    if (size > 0) {
        const m = linux.mmap(null, size, .{ .READ = true }, .{ .TYPE = .PRIVATE }, fd, 0);
        if (linux.errno(m) != .SUCCESS) {
            eprint("rload: cannot read {s}\n", .{path});
            return 5;
        }
        bytes = @as([*]const u8, @ptrFromInt(m))[0..size];
    }

    const plan = switch (elf.parse_with(bytes, config.fault != .allow_wx)) {
        .refused => |r| {
            eprint("rload: refused: {s}: {s} [{d}]\n", .{ @tagName(r.code), elf.explain(r.code), r.detail });
            return 3;
        },
        .ok => |p| p,
    };

    if (explain_only) {
        oprint("{s}: {s}, entry 0x{x}\n", .{ path, if (plan.kind == .exec) "fixed addresses (ET_EXEC)" else "position independent (ET_DYN), placed at 0x10000000", plan.entry });
        for (plan.loads[0..plan.n_load], 0..) |l, i| {
            oprint("  segment {d}: 0x{x}..0x{x}  file 0x{x}+0x{x}  {s}{s}{s}\n", .{
                i,                                                  l.vaddr,                                            l.vaddr + l.memsz,        l.offset, l.filesz,
                if (l.flags & elf.PF_R != 0) @as([]const u8, "r") else "-", if (l.flags & elf.PF_W != 0) @as([]const u8, "w") else "-", if (l.flags & elf.PF_X != 0) @as([]const u8, "x") else "-",
            });
        }
        oprint("  relocations: {d} (R_X86_64_RELATIVE)\n", .{plan.n_rela});
        oprint("rload: loadable\n", .{});
        return 0;
    }

    // run it, in a child
    const pid_rc = linux.fork();
    if (linux.errno(pid_rc) != .SUCCESS) {
        eprint("rload: fork failed\n", .{});
        return 5;
    }
    if (pid_rc == 0) launch.child(bytes, &plan, gargs[0 .. ng + 1], limits);
    var status: i32 = 0;
    while (true) {
        const r = linux.wait4(@intCast(pid_rc), &status, 0, null);
        if (linux.errno(r) == .INTR) continue;
        if (linux.errno(r) != .SUCCESS) {
            eprint("rload: wait failed\n", .{});
            return 5;
        }
        break;
    }
    const ustatus: u32 = @bitCast(status);
    if (linux.W.IFEXITED(ustatus)) {
        const code: u8 = @intCast(linux.W.EXITSTATUS(ustatus));
        return if (config.fault == .wrong_exit) 0 else code; // the control loader: the guest's exit status is lost
    }
    const sig: u32 = @intFromEnum(linux.W.TERMSIG(ustatus));
    eprint("rload: guest killed by signal {d} ({s}){s}{s}\n", .{ sig, signame(sig), if (why(sig).len > 0) ": " else "", why(sig) });
    return 4;
}
