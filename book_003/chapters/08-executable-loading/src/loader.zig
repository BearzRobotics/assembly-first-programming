//! The loader proper: map the segments of an ELF file, build the initial stack the way the kernel does, and jump.
//! Linux system calls are made directly through std.os.linux: this is the kernel's job (fs/binfmt_elf.c), done in user space.
const std = @import("std");
const linux = std.os.linux;
const elf = @import("elf64.zig");

/// Where an ET_DYN program and its interpreter go.  The kernel picks these at random (ASLR); we pick fixed, distant addresses
/// so that the loader's own (randomized) mappings cannot be in the way, and so that every run looks the same.
pub const main_base: u64 = 0x1000_0000_0000;
pub const interp_base: u64 = 0x2000_0000_0000;

pub const AT = struct {
    pub const NULL = 0;
    pub const PHDR = 3;
    pub const PHENT = 4;
    pub const PHNUM = 5;
    pub const PAGESZ = 6;
    pub const BASE = 7;
    pub const FLAGS = 8;
    pub const ENTRY = 9;
    pub const UID = 11;
    pub const EUID = 12;
    pub const GID = 13;
    pub const EGID = 14;
    pub const PLATFORM = 15;
    pub const HWCAP = 16;
    pub const CLKTCK = 17;
    pub const SECURE = 23;
    pub const RANDOM = 25;
    pub const HWCAP2 = 26;
    pub const EXECFN = 31;
    pub const SYSINFO_EHDR = 33;
    pub const MINSIGSTKSZ = 51;
};

/// The entries we copy from the kernel's own vector (the one the loader was started with) when the value is not zero.
pub const forwarded = [_]usize{ AT.PAGESZ, AT.UID, AT.EUID, AT.GID, AT.EGID, AT.HWCAP, AT.HWCAP2, AT.CLKTCK, AT.SECURE, AT.SYSINFO_EHDR, AT.MINSIGSTKSZ };

pub const MapError = error{ OpenFailed, MapFailed, ReadFailed, ProtectFailed, NoProgramHeaders };

pub const Mapped = struct { base: u64, entry: u64, phdr_addr: u64, lo: u64, hi: u64 };

fn prot_of(flags: u32) linux.PROT {
    return .{ .READ = flags & elf.PF_R != 0, .WRITE = flags & elf.PF_W != 0, .EXEC = flags & elf.PF_X != 0 };
}

pub fn open_ro(path: [:0]const u8) MapError!i32 {
    const rc = linux.open(path.ptr, .{ .ACCMODE = .RDONLY }, 0);
    if (linux.errno(rc) != .SUCCESS) return error.OpenFailed;
    return @intCast(rc);
}

pub fn file_size(fd: i32) u64 {
    return linux.lseek(fd, 0, linux.SEEK.END);
}

/// Map every PT_LOAD of `img` at `base` + its virtual address.  Each segment: an anonymous read-write mapping over the pages it
/// touches (anonymous pages are zero, which is what the bss needs), a copy of the file bytes into it, then mprotect to the
/// permissions the segment asks for.  The kernel maps the file itself and lets pages arrive on demand; we copy.  The result is
/// the same bytes at the same addresses.
pub fn map_image(fd: i32, img: *const elf.Image, base: u64) MapError!Mapped {
    var lo: u64 = std.math.maxInt(u64);
    var hi: u64 = 0;
    var phdr_addr: u64 = 0;
    for (img.loads[0..img.nloads]) |l| {
        const seg_lo = elf.down(base + l.vaddr);
        const seg_hi = elf.up(base + l.vaddr + l.memsz);
        const rc = linux.mmap(@ptrFromInt(seg_lo), seg_hi - seg_lo, .{ .READ = true, .WRITE = true }, .{ .TYPE = .PRIVATE, .ANONYMOUS = true, .FIXED_NOREPLACE = true }, -1, 0);
        if (linux.errno(rc) != .SUCCESS or rc != seg_lo) return error.MapFailed;
        var done: u64 = 0;
        while (done < l.filesz) {
            const n = linux.pread(fd, @ptrFromInt(base + l.vaddr + done), l.filesz - done, @intCast(l.offset + done));
            if (linux.errno(n) != .SUCCESS or n == 0) return error.ReadFailed;
            done += n;
        }
        if (linux.errno(linux.mprotect(@ptrFromInt(seg_lo), seg_hi - seg_lo, prot_of(l.flags))) != .SUCCESS) return error.ProtectFailed;
        lo = @min(lo, seg_lo);
        hi = @max(hi, seg_hi);
        const phoff = img.ehdr.phoff;
        if (phoff >= l.offset and phoff + @as(u64, img.ehdr.phnum) * @sizeOf(elf.Phdr) <= l.offset + l.filesz) phdr_addr = base + l.vaddr + (phoff - l.offset);
    }
    if (phdr_addr == 0) return error.NoProgramHeaders;
    return .{ .base = base, .entry = base + img.ehdr.entry, .phdr_addr = phdr_addr, .lo = lo, .hi = hi };
}

pub const Aux = struct { key: usize, value: usize };

pub const StackSpec = struct {
    argv: []const [:0]const u8,
    envp: []const [*:0]const u8,
    execfn: [:0]const u8,
    /// Values we compute (PHDR, PHENT, PHNUM, BASE, ENTRY, ...); the kernel's forwarded entries are added by `build_stack`.
    aux: []const Aux,
    drop: ?usize = null, // leave this auxv type out (exercise 4)
    entry: u64,
};

const stack_size = 8 << 20;

/// Lay the initial stack out exactly as the kernel does, from the top down:
///   strings (file name, platform, 16 random bytes, environment, arguments)   then, below them, 16-byte aligned:
///   sp ->  argc | argv[0..argc-1] | NULL | envp[0..] | NULL | (type, value) pairs ... | AT_NULL, 0
/// and returns the stack pointer.  One spare word below sp holds the entry address, for the jump below.
pub fn build_stack(spec: StackSpec) MapError!usize {
    const rc = linux.mmap(null, stack_size, .{ .READ = true, .WRITE = true }, .{ .TYPE = .PRIVATE, .ANONYMOUS = true, .STACK = true }, -1, 0);
    if (linux.errno(rc) != .SUCCESS) return error.MapFailed;
    var top: usize = rc + stack_size;

    const S = struct {
        fn push(t: *usize, bytes: []const u8) usize { // bytes, then a NUL
            t.* -= bytes.len + 1;
            const dst: [*]u8 = @ptrFromInt(t.*);
            @memcpy(dst[0..bytes.len], bytes);
            dst[bytes.len] = 0;
            return t.*;
        }
    };
    const execfn_addr = S.push(&top, spec.execfn);
    const platform_addr = S.push(&top, "x86_64");
    top -= 16;
    const random_addr = top;
    const own_random = linux.getauxval(AT.RANDOM);
    const rnd: [*]u8 = @ptrFromInt(random_addr);
    if (own_random != 0) @memcpy(rnd[0..16], @as([*]const u8, @ptrFromInt(own_random))[0..16]) else @memset(rnd[0..16], 0x5a);

    var envp_addrs: [256]usize = undefined;
    for (spec.envp, 0..) |e, i| envp_addrs[i] = S.push(&top, std.mem.span(e));
    var argv_addrs: [64]usize = undefined;
    for (spec.argv, 0..) |a, i| argv_addrs[i] = S.push(&top, a);

    var aux: [32]Aux = undefined;
    var n: usize = 0;
    for (spec.aux) |a| {
        aux[n] = a;
        n += 1;
    }
    for (forwarded) |k| {
        const v = linux.getauxval(k);
        if (v == 0 and k != AT.SECURE) continue;
        aux[n] = .{ .key = k, .value = v };
        n += 1;
    }
    aux[n] = .{ .key = AT.PLATFORM, .value = platform_addr };
    aux[n + 1] = .{ .key = AT.RANDOM, .value = random_addr };
    aux[n + 2] = .{ .key = AT.EXECFN, .value = execfn_addr };
    n += 3;
    if (spec.drop) |d| {
        var m: usize = 0;
        for (aux[0..n]) |a| {
            if (a.key == d) continue;
            aux[m] = a;
            m += 1;
        }
        n = m;
    }

    const words = 1 + spec.argv.len + 1 + spec.envp.len + 1 + 2 * (n + 1);
    var sp = (top - words * 8) & ~@as(usize, 15);
    sp -= 16; // room for the entry word below the final sp and to keep sp 16-byte aligned
    const w: [*]usize = @ptrFromInt(sp);
    var i: usize = 0;
    w[i] = spec.argv.len;
    i += 1;
    for (spec.argv, 0..) |_, k| {
        w[i] = argv_addrs[k];
        i += 1;
    }
    w[i] = 0;
    i += 1;
    for (spec.envp, 0..) |_, k| {
        w[i] = envp_addrs[k];
        i += 1;
    }
    w[i] = 0;
    i += 1;
    for (aux[0..n]) |a| {
        w[i] = a.key;
        w[i + 1] = a.value;
        i += 2;
    }
    w[i] = AT.NULL;
    w[i + 1] = 0;
    const entry_slot: *usize = @ptrFromInt(sp - 8);
    entry_slot.* = spec.entry;
    return sp;
}

/// What execve does to the old process image besides replacing the memory: signals that had a handler go back to the default
/// action (the handler's code is about to disappear), ignored signals stay ignored.  Our loader runs inside a Zig process
/// whose start-up code may have installed handlers, and the guest would inherit them if we left them.
pub fn reset_signals_like_exec() void {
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

/// Start the program: a fresh process has zeroed registers, the stack pointer at argc, and nothing else of ours.
/// There is no Zig for "set rsp and jump", so this is assembly, and it is the only assembly in the loader.  Setting rsp to the
/// spare word below the real stack pointer and executing `ret` jumps to the entry address stored there *and* leaves rsp at argc,
/// so no register has to be kept for the jump and all of them can be cleared first.
pub fn jump(sp: usize) noreturn {
    asm volatile (
        \\ movq %[slot], %%rsp
        \\ xorl %%eax, %%eax
        \\ xorl %%ebx, %%ebx
        \\ xorl %%ecx, %%ecx
        \\ xorl %%edx, %%edx
        \\ xorl %%esi, %%esi
        \\ xorl %%edi, %%edi
        \\ xorl %%ebp, %%ebp
        \\ xorl %%r8d, %%r8d
        \\ xorl %%r9d, %%r9d
        \\ xorl %%r10d, %%r10d
        \\ xorl %%r11d, %%r11d
        \\ xorl %%r12d, %%r12d
        \\ xorl %%r13d, %%r13d
        \\ xorl %%r14d, %%r14d
        \\ xorl %%r15d, %%r15d
        \\ ret
        :
        : [slot] "r" (sp - 8),
    );
    unreachable;
}
