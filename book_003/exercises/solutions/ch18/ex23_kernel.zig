//! Exercises 2 and 3 in one kernel (scenario=pfw | div0skip), built with
//!   zig build -Dkernel=../../exercises/solutions/ch18/ex23_kernel.zig --prefix out/ex23     (from the chapter directory)
//! pfw:      a WRITE to an unmapped page: the page-fault error code then has bit 1 (W/R) set, so the code is 2, not 0.
//! div0skip: the divide-error handler steps over the failing instruction (the 2-byte `divl %ecx`) and the program carries on.
const std = @import("std");
const bootinfo = @import("bootinfo");
const serial = @import("serial");
const cmdline = @import("cmdline");
const cpu = @import("cpu");
const gdt = @import("gdt");
const idt = @import("idt");
const isr = @import("isr");

pub const panic = std.debug.FullPanic(fail);

fn fail(msg: []const u8, _: ?usize) noreturn {
    serial.print("kernel: panic: {s}\n", .{msg});
    serial.qemuExit(0x7F);
}

fn onPageFault(f: *isr.Frame) callconv(.c) void {
    serial.print("page fault error={x} cr2={x}: ", .{ f.error_code, cpu.readCr2() });
    const e = f.error_code;
    serial.print("{s}, {s}, {s}\n", .{
        if (e & 1 != 0) "protection violation" else "page not present",
        if (e & 2 != 0) "write" else "read",
        if (e & 4 != 0) "user mode" else "supervisor mode",
    });
    serial.qemuExit(0x10);
}

fn onDivide(f: *isr.Frame) callconv(.c) void {
    serial.print("divide error at {x}: stepping over the 2-byte instruction\n", .{f.rip});
    f.rip += 2; // `divl %ecx` is f7 f1
}

fn onOther(f: *isr.Frame) callconv(.c) void {
    serial.print("unexpected interrupt {d}\n", .{f.vector});
    serial.qemuExit(0x7C);
}

export fn kmain(info: *const bootinfo.BootInfo) callconv(.c) noreturn {
    serial.init();
    gdt.init();
    for (0..isr.vectors) |v| isr.register(@intCast(v), onOther);
    isr.register(0, onDivide);
    isr.register(14, onPageFault);
    idt.init();
    const which = cmdline.get(info.commandLine(), "scenario") orelse "none";
    if (std.mem.eql(u8, which, "pfw")) {
        const p: *volatile u8 = @ptrFromInt(0x4000_0000);
        p.* = 1;
    } else if (std.mem.eql(u8, which, "div0skip")) {
        var eax: u32 = 0;
        asm volatile (
            \\ xorl %%edx, %%edx
            \\ movl $1, %%eax
            \\ xorl %%ecx, %%ecx
            \\ divl %%ecx
            \\ movl %%eax, %[out]
            : [out] "=m" (eax),
            :
            : .{ .rax = true, .rcx = true, .rdx = true, .memory = true });
        serial.print("survived the divide error: eax={d}\n", .{eax});
        serial.qemuExit(0x10);
    }
    serial.print("nothing happened\n", .{});
    serial.qemuExit(0x7C);
}
