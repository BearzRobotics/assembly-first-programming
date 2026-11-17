//! A kernel that takes interrupts: it installs a GDT and an IDT, then runs the scenario named on the command line
//! (scenario=int3 | timer | div0 | pf | gp | ud). Each scenario provokes one event and shows what the handler saw.
const std = @import("std");
const bootinfo = @import("bootinfo");
const serial = @import("serial");
const cmdline = @import("cmdline");
const cpu = @import("cpu");
const gdt = @import("gdt");
const idt = @import("idt");
const isr = @import("isr");
const pic = @import("pic");

pub const panic = std.debug.FullPanic(fail);

fn fail(msg: []const u8, _: ?usize) noreturn {
    serial.print("kernel: panic: {s}\n", .{msg});
    serial.qemuExit(0x7F);
}

const exit_ok = 0x10; // isa-debug-exit: QEMU's status becomes (0x10 << 1) | 1 = 33
const exit_bad = 0x7C;

const names = [_][]const u8{
    "divide error", "debug", "non-maskable interrupt", "breakpoint", "overflow", "bound range exceeded",
    "invalid opcode", "device not available", "double fault", "coprocessor segment overrun", "invalid TSS",
    "segment not present", "stack-segment fault", "general protection fault", "page fault",
};

fn name(v: u64) []const u8 {
    return if (v < names.len) names[@intCast(v)] else "reserved";
}

var expected: u64 = 0xFFFF; // the vector the running scenario provokes
var ticks: u32 = 0;

// -- handlers ------------------------------------------------------------------------------------------------------

/// The fatal exceptions: report what the processor saved, then end the run. (A real kernel would kill the process or panic.)
fn report(f: *isr.Frame) callconv(.c) void {
    serial.print("exception {d} ({s}) error={x} rip={x} cs={x}\n", .{ f.vector, name(f.vector), f.error_code, f.rip, f.cs });
    if (f.vector == 14) serial.print("  cr2={x}\n", .{cpu.readCr2()});
    serial.qemuExit(if (f.vector == expected) exit_ok else exit_bad);
}

/// Breakpoint: change the interrupted program's rax and return. Everything else must come back unchanged.
fn onBreakpoint(f: *isr.Frame) callconv(.c) void {
    serial.print("exception 3 (breakpoint) rip={x}; setting the saved rax to 0x42\n", .{f.rip});
    f.rax = 0x42;
}

fn onTimer(_: *isr.Frame) callconv(.c) void {
    ticks += 1;
    pic.eoi(0);
}

fn onUnexpected(f: *isr.Frame) callconv(.c) void {
    serial.print("unexpected interrupt {d}\n", .{f.vector});
    serial.qemuExit(exit_bad);
}

// -- scenarios -----------------------------------------------------------------------------------------------------

export fn trigger_div0() callconv(.c) void {
    asm volatile (
        \\ xorl %%edx, %%edx
        \\ movl $1, %%eax
        \\ xorl %%ecx, %%ecx
        \\ divl %%ecx
        ::: .{ .rax = true, .rcx = true, .rdx = true });
}

export fn trigger_pf() callconv(.c) void {
    const unmapped: *volatile u8 = @ptrFromInt(0x4000_0000); // the loader maps only the first 1 GiB
    _ = unmapped.*;
}

export fn trigger_gp() callconv(.c) void {
    asm volatile (
        \\ movw $0x1234, %%ax
        \\ movw %%ax, %%ds
        ::: .{ .rax = true });
}

export fn trigger_ud() callconv(.c) void {
    asm volatile ("ud2");
}

fn scenarioInt3() void {
    var a: u64 = 0;
    var b: u64 = 0;
    var c: u64 = 0;
    asm volatile (
        \\ movq $0x1111, %%rbx
        \\ movq $0x2222, %%r12
        \\ xorl %%eax, %%eax
        \\ int3
        \\ movq %%rax, %[a]
        \\ movq %%rbx, %[b]
        \\ movq %%r12, %[c]
        : [a] "=m" (a),
          [b] "=m" (b),
          [c] "=m" (c),
        :
        : .{ .rax = true, .rbx = true, .r12 = true, .memory = true });
    serial.print("after the breakpoint: rax={x} rbx={x} r12={x}\n", .{ a, b, c });
    serial.qemuExit(if (a == 0x42 and b == 0x1111 and c == 0x2222) exit_ok else exit_bad);
}

fn scenarioTimer() void {
    pic.init(0xFE, 0xFF); // only IRQ 0 (the timer) is allowed through
    pic.startTimer(100);
    while (ticks < 5) cpu.waitForInterrupt();
    cpu.cli();
    serial.print("timer: {d} ticks counted by the interrupt handler\n", .{ticks});
    serial.qemuExit(exit_ok);
}

export fn kmain(info: *const bootinfo.BootInfo) callconv(.c) noreturn {
    serial.init();
    if (info.magic != bootinfo.magic) serial.qemuExit(0x7D);
    gdt.init();
    for (0..isr.vectors) |v| isr.register(@intCast(v), onUnexpected);
    for ([_]u8{ 0, 6, 13, 14 }) |v| isr.register(v, report);
    isr.register(3, onBreakpoint);
    isr.register(pic.first_vector, onTimer);
    idt.init();
    serial.print("kernel: GDT and IDT loaded\n", .{});

    const which = cmdline.get(info.commandLine(), "scenario") orelse "none";
    serial.print("kernel: scenario {s}\n", .{which});
    if (std.mem.eql(u8, which, "int3")) {
        @call(.never_inline, scenarioInt3, .{}); // never inline: the report names the function the fault happened in
    } else if (std.mem.eql(u8, which, "timer")) {
        @call(.never_inline, scenarioTimer, .{});
    } else if (std.mem.eql(u8, which, "div0")) {
        expected = 0;
        @call(.never_inline, trigger_div0, .{});
    } else if (std.mem.eql(u8, which, "pf")) {
        expected = 14;
        @call(.never_inline, trigger_pf, .{});
    } else if (std.mem.eql(u8, which, "gp")) {
        expected = 13;
        @call(.never_inline, trigger_gp, .{});
    } else if (std.mem.eql(u8, which, "ud")) {
        expected = 6;
        @call(.never_inline, trigger_ud, .{});
    }
    serial.print("kernel: nothing happened\n", .{});
    serial.qemuExit(exit_bad);
}
