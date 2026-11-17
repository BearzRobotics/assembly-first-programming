//! rt: a small runtime for Linux x86-64 programs that have no C library and no Zig start-up code (Chapter 24).
//! It does what the code that runs before `main` and after it has to do:  find the arguments, the environment and the auxiliary
//! vector on the stack the kernel built; optionally set up thread-local storage; call the program; run the exit handlers;
//! flush the output buffer; leave through exit_group.  It also provides the services a program expects from a runtime:
//! buffered output, an allocator, atexit, and a policy for what happens when the program panics.
const std = @import("std");
const linux = std.os.linux;
const elf = std.elf;
const FreeList = @import("freelist").FreeList;

/// Everything the kernel put on the initial stack (section 24.3).
pub const Process = struct {
    argc: usize,
    argv: [*][*:0]u8,
    envp: [*:null]?[*:0]u8,
    auxv: [*]elf.Auxv,
    phdrs: []elf.ElfN.Phdr,

    pub fn arg(self: *const Process, i: usize) ?[:0]const u8 {
        return if (i < self.argc) std.mem.span(self.argv[i]) else null;
    }

    pub fn envCount(self: *const Process) usize {
        var n: usize = 0;
        while (self.envp[n] != null) n += 1;
        return n;
    }

    pub fn getenv(self: *const Process, name: []const u8) ?[]const u8 {
        var i: usize = 0;
        while (self.envp[i]) |e| : (i += 1) {
            const s = std.mem.span(e);
            if (s.len > name.len and s[name.len] == '=' and std.mem.eql(u8, s[0..name.len], name)) return s[name.len + 1 ..];
        }
        return null;
    }

    /// One entry of the auxiliary vector, or null if the kernel did not provide it.
    pub fn aux(self: *const Process, key: usize) ?usize {
        var i: usize = 0;
        while (self.auxv[i].a_type != elf.AT.NULL) : (i += 1) {
            if (self.auxv[i].a_type == key) return self.auxv[i].a_un.a_val;
        }
        return null;
    }
};

pub var process: Process = undefined;

pub const Options = struct {
    /// Set up thread-local storage before main (what std's own start-up does): without it, any `threadlocal` access crashes.
    tls: bool = true,
};

/// The three instructions of the entry point.  The kernel enters with rsp pointing at argc and no stack frame, which is why this is the
/// one piece of code that cannot be Zig.  The root file must DECLARE `_start` itself (`pub export fn _start() callconv(.naked) noreturn
/// { asm volatile (rt.start_asm : : [entry] "X" (&rt.Entry(main, .{}).entry)); }`): Zig's own start-up code exports a `_start` unless it
/// finds one declared in the root file (section 24.3).
pub const start_asm =
    \\ xorl %%ebp, %%ebp
    \\ movq %%rsp, %%rdi
    \\ andq $-16, %%rsp
    \\ callq %[entry:P]
;

/// The C-ABI function that `_start` calls, specialised for the program's `main` and options.
pub fn Entry(comptime main_fn: fn (*const Process) u8, comptime opts: Options) type {
    return struct {
        pub fn entry(sp: [*]usize) callconv(.c) noreturn {
            run(sp, main_fn, opts);
        }
    };
}

fn run(sp: [*]usize, comptime main_fn: fn (*const Process) u8, comptime opts: Options) noreturn {
    @setRuntimeSafety(false); // nothing below may panic: the panic path itself needs the runtime to be ready
    const argc = sp[0];
    const argv: [*][*:0]u8 = @ptrCast(sp + 1);
    const envp: [*:null]?[*:0]u8 = @ptrCast(@alignCast(argv + argc + 1));
    var n: usize = 0;
    while (envp[n] != null) n += 1;
    const auxv: [*]elf.Auxv = @ptrCast(@alignCast(envp + n + 1));
    var at_phdr: usize = 0;
    var at_phnum: usize = 0;
    var i: usize = 0;
    while (auxv[i].a_type != elf.AT.NULL) : (i += 1) {
        switch (auxv[i].a_type) {
            elf.AT.PHDR => at_phdr = auxv[i].a_un.a_val,
            elf.AT.PHNUM => at_phnum = auxv[i].a_un.a_val,
            else => {},
        }
    }
    process = .{ .argc = argc, .argv = argv, .envp = envp, .auxv = auxv, .phdrs = @as([*]elf.ElfN.Phdr, @ptrFromInt(at_phdr))[0..at_phnum] };
    if (opts.tls) linux.tls.initStatic(process.phdrs);
    exit(main_fn(&process));
}

// ---- exit handlers and leaving ---------------------------------------------------------------------------------

var handlers: [8]?*const fn () void = @splat(null);
var nhandlers: usize = 0;

/// Run `f` when the program exits normally, last registered first (like C's atexit).  Returns false if the table is full.
pub fn atexit(f: *const fn () void) bool {
    if (nhandlers == handlers.len) return false;
    handlers[nhandlers] = f;
    nhandlers += 1;
    return true;
}

/// Normal termination: exit handlers (last in, first out), then the output buffer, then the kernel.
pub fn exit(code: u8) noreturn {
    while (nhandlers > 0) {
        nhandlers -= 1;
        handlers[nhandlers].?();
    }
    flush();
    linux.exit_group(code);
}

// ---- buffered output --------------------------------------------------------------------------------------------

var obuf: [256]u8 = undefined;
var olen: usize = 0;

pub fn write(fd: i32, bytes: []const u8) void {
    var rest = bytes;
    while (rest.len > 0) {
        const r = linux.write(fd, rest.ptr, rest.len);
        if (linux.errno(r) != .SUCCESS) return;
        rest = rest[r..];
    }
}

pub fn flush() void {
    if (olen > 0) write(1, obuf[0..olen]);
    olen = 0;
}

/// Standard output, buffered: bytes leave when the buffer is full, at flush(), and at exit.
pub fn put(bytes: []const u8) void {
    for (bytes) |b| {
        if (olen == obuf.len) flush();
        obuf[olen] = b;
        olen += 1;
    }
}

pub fn print(comptime fmt: []const u8, args: anytype) void {
    var tmp: [512]u8 = undefined;
    put(std.fmt.bufPrint(&tmp, fmt, args) catch "<output too long>\n");
}

// ---- memory ---------------------------------------------------------------------------------------------------------

var heap_bytes: [1 << 20]u8 align(16) = undefined;
var heap_list: FreeList = undefined;
var heap_ready = false;

/// The runtime's allocator: Chapter 7's boundary-tag free list over a static 1 MiB region (the program's .bss).
pub fn heap() std.mem.Allocator {
    if (!heap_ready) {
        heap_list = FreeList.init(&heap_bytes, .first_fit);
        heap_ready = true;
    }
    return heap_list.allocator();
}

// ---- what happens when the program breaks a rule ------------------------------------------------------------------------

/// The runtime's policy: say what happened on standard error, skip the exit handlers (the program's state is not trusted), leave with 101.
pub fn panicHandler(msg: []const u8, _: ?usize) noreturn {
    write(2, "runtime panic: ");
    write(2, msg);
    write(2, "\n");
    linux.exit_group(101);
}

/// Put `pub const panic = rt.panic;` in the root file: Zig's safety checks (bounds, overflow, unreachable, @panic) then call panicHandler.
pub const panic = std.debug.FullPanic(panicHandler);
