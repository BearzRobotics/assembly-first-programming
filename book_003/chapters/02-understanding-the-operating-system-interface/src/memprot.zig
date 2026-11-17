// 2.6: memory protection. The kernel gives each process pages with permissions; the hardware enforces them, and a forbidden
// access ends the process with SIGSEGV. Each trial runs in a child so that the parent can report how it ended.
const std = @import("std");
const linux = std.os.linux;
const sys = @import("sys");
const pr = @import("pr.zig");

// Without this, Debug builds install a SIGSEGV handler that prints a stack trace; we want the plain kernel behaviour.
pub const std_options: std.Options = .{ .enable_segfault_handler = false };

fn trial(comptime name: []const u8, comptime body: fn () void) void {
    const pid = linux.fork();
    if (pid == 0) {
        body();
        linux.exit_group(0); // reached only if the access was allowed
    }
    var status: i32 = 0;
    _ = linux.waitpid(@intCast(pid), &status, 0);
    const st: u32 = @bitCast(status);
    if (linux.W.IFSIGNALED(st)) {
        pr.print("{s}: killed by signal {d} ({s})\n", .{ name, @intFromEnum(linux.W.TERMSIG(st)), @tagName(linux.W.TERMSIG(st)) });
    } else {
        pr.print("{s}: ran to the end\n", .{name});
    }
}

fn touchRead(addr: usize) void {
    const p: *allowzero volatile u8 = @ptrFromInt(addr);
    _ = p.*;
}
fn touchWrite(addr: usize) void {
    const p: *allowzero volatile u8 = @ptrFromInt(addr);
    p.* = 1;
}

fn readWriteOk() void {
    const m = sys.mapAnon(4096, .{ .READ = true, .WRITE = true }) catch return;
    touchWrite(@intFromPtr(m.ptr));
    touchRead(@intFromPtr(m.ptr));
}
fn readNone() void {
    const m = sys.mapAnon(4096, .{}) catch return; // PROT_NONE: no access at all
    touchRead(@intFromPtr(m.ptr));
}
fn writeReadOnly() void {
    const m = sys.mapAnon(4096, .{ .READ = true }) catch return;
    touchRead(@intFromPtr(m.ptr)); // reading is allowed ...
    touchWrite(@intFromPtr(m.ptr)); // ... writing is not
}
fn useAfterUnmap() void {
    const m = sys.mapAnon(4096, .{ .READ = true, .WRITE = true }) catch return;
    sys.unmap(m);
    touchRead(@intFromPtr(m.ptr));
}
fn nullPointer() void {
    touchRead(0);
}
fn kernelAddress() void {
    touchRead(0xffff_ffff_8000_0000); // the kernel's half of the address space
}

pub fn main() void {
    trial("read and write a read-write page", readWriteOk);
    trial("read a PROT_NONE page", readNone);
    trial("write a read-only page", writeReadOnly);
    trial("read after munmap", useAfterUnmap);
    trial("read address 0", nullPointer);
    trial("read a kernel address", kernelAddress);
}
