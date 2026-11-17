//! Turning a plan into a running program, in a child process: set the limits, map the segments, apply the relocations, build the
//! stack, install the system-call filter, jump.  Only raw system calls and plain memory operations are used after the fork: nothing
//! here allocates, and a failure is a message on standard error and exit status 5.
const std = @import("std");
const linux = std.os.linux;
const config = @import("config");
const elf = @import("elf.zig");
const policy = @import("policy.zig");

/// Where a position-independent program is placed: fixed, so that every run looks the same and the loader's own (randomised)
/// mappings are far away.  A program at fixed addresses is mapped where it says.
pub const DYN_BASE: u64 = 0x1000_0000;
const STACK_SIZE: usize = 1 << 20;
const PAGE = 4096;

pub const Limits = struct { cpu_seconds: u32, mem_mib: u64, policy: policy.Policy };

fn die(msg: []const u8) noreturn {
    _ = linux.write(2, msg.ptr, msg.len);
    linux.exit_group(5);
}

fn prot_of(flags: u32) linux.PROT {
    return .{ .READ = flags & elf.PF_R != 0, .WRITE = flags & elf.PF_W != 0, .EXEC = flags & elf.PF_X != 0 };
}

fn setrlimit(res: linux.rlimit_resource, soft: u64, hard: u64) void {
    const lim = linux.rlimit{ .cur = soft, .max = hard };
    if (linux.errno(linux.setrlimit(res, &lim)) != .SUCCESS) die("rload: cannot set a resource limit\n");
}

/// The resource limits of the guest: CPU time (the signal SIGXCPU at the soft limit, SIGKILL one second later), address space,
/// open files, core files.  Limits are inherited and cannot be raised by a process that is not privileged.
pub fn set_limits(l: Limits) void {
    if (config.fault == .no_rlimit) return; // the control loader: the limits are never set
    setrlimit(.CPU, l.cpu_seconds, l.cpu_seconds + 1);
    setrlimit(.AS, l.mem_mib << 20, l.mem_mib << 20);
    setrlimit(.NOFILE, 8, 8);
    setrlimit(.CORE, 0, 0);
}

/// Map every segment at `base` + its address: an anonymous read-write mapping over the pages it covers (anonymous pages are zero,
/// which is what the bss needs), the file bytes copied in.  The final protections come after the relocations.
pub fn map_segments(bytes: []const u8, plan: *const elf.Plan, base: u64) void {
    for (plan.loads[0..plan.n_load]) |l| {
        const lo = (base + l.vaddr) & ~@as(u64, PAGE - 1);
        const hi = (base + l.vaddr + l.memsz + PAGE - 1) & ~@as(u64, PAGE - 1);
        const rc = linux.mmap(@ptrFromInt(lo), hi - lo, .{ .READ = true, .WRITE = true }, .{ .TYPE = .PRIVATE, .ANONYMOUS = true, .FIXED_NOREPLACE = true }, -1, 0);
        if (linux.errno(rc) != .SUCCESS or rc != lo) die("rload: cannot map a segment at its address (in use, or over the address-space limit)\n");
        const dst: [*]u8 = @ptrFromInt(base + l.vaddr);
        @memcpy(dst[0..@intCast(l.filesz)], bytes[@intCast(l.offset)..@intCast(l.offset + l.filesz)]);
    }
}

pub fn protect_segments(plan: *const elf.Plan, base: u64) void {
    for (plan.loads[0..plan.n_load]) |l| {
        const lo = (base + l.vaddr) & ~@as(u64, PAGE - 1);
        const hi = (base + l.vaddr + l.memsz + PAGE - 1) & ~@as(u64, PAGE - 1);
        if (linux.errno(linux.mprotect(@ptrFromInt(lo), hi - lo, prot_of(l.flags))) != .SUCCESS) die("rload: mprotect failed\n");
    }
}

/// R_X86_64_RELATIVE: the 8 bytes at `base + offset` become `base + addend`.  (The parser has already checked every entry.)
pub fn relocate(plan: *const elf.Plan, base: u64) void {
    if (config.fault == .skip_reloc) return; // the control loader: the relocations are never applied
    for (0..plan.n_rela) |k| {
        const e = plan.rela[k * 24 ..][0..24];
        const target = std.mem.readInt(u64, e[0..8], .little);
        const info = std.mem.readInt(u64, e[8..16], .little);
        const addend = std.mem.readInt(i64, e[16..24], .little);
        if (@as(u32, @truncate(info)) != 8) continue; // R_X86_64_NONE
        const p: *align(1) u64 = @ptrFromInt(base + target);
        p.* = base +% @as(u64, @bitCast(addend));
    }
}

pub const AT_NULL = 0;
pub const AT_PHDR = 3;
pub const AT_PHENT = 4;
pub const AT_PHNUM = 5;
pub const AT_PAGESZ = 6;
pub const AT_ENTRY = 9;
pub const AT_SECURE = 23;
pub const AT_RANDOM = 25;

/// The guest's stack: one mapping with a guard page below it (reading or writing the guard page is a segmentation fault), and on
/// it, from the top: the argument strings, 16 bytes for AT_RANDOM, and below them, 16-byte aligned, argc, argv[], 0, envp (empty), 0,
/// and the auxiliary vector.  Returns the initial stack pointer.
pub fn build_stack(args: []const [*:0]const u8, plan: *const elf.Plan, base: u64) usize {
    const rc = linux.mmap(null, STACK_SIZE + PAGE, .{ .READ = true, .WRITE = true }, .{ .TYPE = .PRIVATE, .ANONYMOUS = true }, -1, 0);
    if (linux.errno(rc) != .SUCCESS) die("rload: cannot map a stack\n");
    _ = linux.mprotect(@ptrFromInt(rc), PAGE, .{}); // the guard page
    var top: usize = rc + STACK_SIZE + PAGE;

    var addrs: [64]usize = undefined;
    for (args, 0..) |a, i| {
        const s = std.mem.span(a);
        top -= s.len + 1;
        const dst: [*]u8 = @ptrFromInt(top);
        @memcpy(dst[0..s.len], s);
        dst[s.len] = 0;
        addrs[i] = top;
    }
    top -= 16;
    const random_addr = top;
    _ = linux.getrandom(@ptrFromInt(random_addr), 16, 0);

    var aux: [16][2]usize = undefined;
    var n: usize = 0;
    if (plan.phdr_vaddr) |v| {
        aux[n] = .{ AT_PHDR, base + v };
        n += 1;
    }
    aux[n] = .{ AT_PHENT, 56 };
    aux[n + 1] = .{ AT_PHNUM, plan.phnum };
    aux[n + 2] = .{ AT_PAGESZ, PAGE };
    aux[n + 3] = .{ AT_ENTRY, base + plan.entry };
    aux[n + 4] = .{ AT_SECURE, 0 };
    aux[n + 5] = .{ AT_RANDOM, random_addr };
    n += 6;

    const words = 1 + args.len + 1 + 1 + 2 * (n + 1);
    const sp = (top - words * 8) & ~@as(usize, 15);
    const w: [*]usize = @ptrFromInt(sp);
    var i: usize = 0;
    w[i] = args.len;
    i += 1;
    for (0..args.len) |k| {
        w[i] = addrs[k];
        i += 1;
    }
    w[i] = 0; // end of argv
    w[i + 1] = 0; // end of envp: the guest has no environment
    i += 2;
    for (aux[0..n]) |a| {
        w[i] = a[0];
        w[i + 1] = a[1];
        i += 2;
    }
    w[i] = AT_NULL;
    w[i + 1] = 0;
    return sp;
}

/// The system-call filter.  `no_new_privs` first: the kernel only lets a process install a filter if it can no longer gain
/// privileges through exec (a filter on a set-uid program would be a way to attack it).
fn install_filter(p: policy.Policy) void {
    if (p == .none or config.fault == .no_seccomp) return;
    if (linux.errno(linux.prctl(@intFromEnum(linux.PR.SET_NO_NEW_PRIVS), 1, 0, 0, 0)) != .SUCCESS) die("rload: PR_SET_NO_NEW_PRIVS failed\n");
    var buf: [14]policy.Insn = undefined;
    const prog = policy.strict(&buf);
    const fprog = extern struct { len: u16, filter: [*]const policy.Insn }{ .len = @intCast(prog.len), .filter = prog.ptr };
    // seccomp(SECCOMP_SET_MODE_FILTER = 1, flags = 0, &fprog)
    if (linux.errno(linux.syscall3(.seccomp, 1, 0, @intFromPtr(&fprog))) != .SUCCESS) die("rload: seccomp failed\n");
}

/// What execve does to the old program that a fork does not: signals that had a handler go back to the default action.  The loader
/// is a Zig program whose start-up code installs handlers for SIGSEGV, SIGBUS, SIGILL and SIGFPE (to print a stack trace): if the
/// guest inherited them, its own crash would run the LOADER's code, which then makes system calls the policy forbids (the first
/// version of this loader reported a segmentation fault of the guest as SIGSYS).  Ignored signals stay ignored.
fn reset_signals() void {
    var n: u32 = 1;
    while (n < 65) : (n += 1) {
        if (n == 9 or n == 19) continue; // SIGKILL and SIGSTOP cannot be changed
        const sig: linux.SIG = @enumFromInt(n);
        var old: linux.Sigaction = undefined;
        if (linux.errno(linux.sigaction(sig, null, &old)) != .SUCCESS) continue;
        const addr = @intFromPtr(old.handler.handler);
        if (addr == 0 or addr == 1) continue; // SIG_DFL or SIG_IGN
        var dfl: linux.Sigaction = .{ .handler = .{ .handler = linux.SIG.DFL }, .mask = linux.sigemptyset(), .flags = 0 };
        _ = linux.sigaction(sig, &dfl, null);
    }
}

/// The child: everything between fork and the guest's first instruction.
pub fn child(bytes: []const u8, plan: *const elf.Plan, args: []const [*:0]const u8, limits: Limits) noreturn {
    if (config.fault != .keep_handlers) reset_signals(); // (the control loader keeps the inherited handlers)
    set_limits(limits);
    const base: u64 = if (plan.kind == .dyn) DYN_BASE else 0;
    map_segments(bytes, plan, base);
    relocate(plan, base);
    protect_segments(plan, base);
    const sp = build_stack(args, plan, base);
    install_filter(limits.policy);
    // There is no Zig for "set rsp and jump".  A fresh process has zeroed registers (rdx too: the psABI says it holds a function
    // for atexit), the stack pointer at argc, and nothing else of ours; this is the one place of the loader that is assembly.
    asm volatile (
        \\ movq %%rcx, %%rsp
        \\ xorl %%edx, %%edx
        \\ xorl %%ebp, %%ebp
        \\ jmpq *%%rax
        :
        : [entry] "{rax}" (base + plan.entry),
          [sp] "{rcx}" (sp),
    );
    unreachable;
}
