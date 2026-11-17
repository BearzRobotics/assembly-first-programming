//! Shows that the page permissions the loader sets are enforced by the processor: with the argument "write", the program writes to
//! its own code page, which the loader mapped read-execute, and dies with SIGSEGV; with "stack" it jumps into its stack, which is
//! read-write but not executable, and dies the same way; with anything else it exits quietly.
const std = @import("std");
const linux = std.os.linux;

pub export fn _start() callconv(.naked) noreturn {
    asm volatile (
        \\ xorl %%ebp, %%ebp
        \\ movq %%rsp, %%rdi
        \\ andq $-16, %%rsp
        \\ callq %[entry:P]
        :
        : [entry] "X" (&entry),
    );
}

fn say(comptime s: []const u8) void {
    _ = linux.write(1, s.ptr, s.len);
}

fn entry(sp: [*]usize) callconv(.c) noreturn {
    const argc = sp[0];
    const argv: [*]const ?[*:0]const u8 = @ptrCast(sp + 1);
    const mode: []const u8 = if (argc > 1) std.mem.span(argv[1].?) else "none";
    if (std.mem.eql(u8, mode, "write")) {
        say("writing into my own code...\n");
        const p: *volatile u8 = @ptrFromInt(@intFromPtr(&_start));
        p.* = 0x90;
        say("the write succeeded (this line should never appear)\n");
    } else if (std.mem.eql(u8, mode, "stack")) {
        say("jumping into my stack...\n");
        const f: *const fn () callconv(.c) void = @ptrCast(sp);
        f();
        say("the jump succeeded (this line should never appear)\n");
    } else say("nothing to do\n");
    linux.exit(0);
}
