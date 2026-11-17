//! Independent challenge: the keyboard. IRQ 1 is the PS/2 keyboard controller: every key press and release delivers one byte
//! (a "scancode", set 1 here) at I/O port 0x60. The handler reads it, prints it, and acknowledges the interrupt.
//!   zig build -Dkernel=../../exercises/solutions/ch18/challenge_keys.zig --prefix out/keys
const std = @import("std");
const bootinfo = @import("bootinfo");
const serial = @import("serial");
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

var seen: u32 = 0;

fn onKey(_: *isr.Frame) callconv(.c) void {
    const code = cpu.inb(0x60); // reading the port is what lets the controller send the next byte
    serial.print("keys: scancode 0x{x:0>2}\n", .{code});
    seen += 1;
    pic.eoi(1);
}

fn onOther(f: *isr.Frame) callconv(.c) void {
    serial.print("unexpected interrupt {d}\n", .{f.vector});
    serial.qemuExit(0x7C);
}

export fn kmain(_: *const bootinfo.BootInfo) callconv(.c) noreturn {
    serial.init();
    gdt.init();
    for (0..isr.vectors) |v| isr.register(@intCast(v), onOther);
    isr.register(pic.first_vector + 1, onKey);
    idt.init();
    pic.init(0xFD, 0xFF); // only IRQ 1 (the keyboard) is allowed through
    serial.print("keys: ready\n", .{});
    while (seen < 2) cpu.waitForInterrupt();
    cpu.cli();
    serial.qemuExit(0x10);
}
