//! The little runtime shared by the guests: raw system calls, a way to print, and the entry stub.  A guest is a freestanding Linux
//! program: nothing links a C library or Zig's start-up code into it (that is the point: the loader under test must work with
//! nothing but the ELF file).
const std = @import("std");
pub const linux = std.os.linux;

/// The kernel's (and our loader's) entry convention: the stack pointer points at argc, then argv[], a null, envp[], a null, auxv.
/// Every guest declares `_start` itself (Zig's own start-up code would otherwise claim the name) and puts this text in it: it is
/// the only assembly in a guest, because no stack frame exists yet, so no Zig function can be the entry point.
pub const start_asm =
    \\ xorl %%ebp, %%ebp
    \\ movq %%rsp, %%rdi
    \\ andq $-16, %%rsp
    \\ callq %[entry:P]
;

const root = @import("root");
pub fn entry(sp: [*]usize) callconv(.c) noreturn {
    const argc = sp[0];
    const argv: [*]const [*:0]const u8 = @ptrCast(sp + 1);
    root.guest_main(argc, argv);
    linux.exit(0);
}

pub fn write(fd: usize, s: []const u8) void {
    _ = linux.syscall3(.write, fd, @intFromPtr(s.ptr), s.len);
}
pub fn print(s: []const u8) void {
    write(1, s);
}
pub fn exit(code: u8) noreturn {
    linux.exit(code);
}
pub fn cstr(p: [*:0]const u8) []const u8 {
    return std.mem.span(p);
}
pub fn dec(buf: []u8, v: usize) []const u8 {
    return std.fmt.bufPrint(buf, "{d}", .{v}) catch "?";
}
