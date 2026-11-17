//! One program for four processors: it says which one it is running on and moves one byte through the SPI driver of bus.zig.
//! Only the three things that differ between the machines are separate: the startup code, the serial port, and how to finish.
const std = @import("std");
const builtin = @import("builtin");
const bus = @import("bus.zig");

const arch = builtin.cpu.arch;

comptime {
    switch (arch) {
        .riscv32, .riscv64 => _ = @import("start_rv.zig"),
        .thumb => _ = @import("start_thumb.zig"),
        .avr => _ = @import("start_avr.zig"),
        else => @compileError("no startup code for this architecture"),
    }
}

// ---- the serial port, per architecture ----
const stellaris_uart0: usize = 0x4000_C000; // the LM3S6965's UART0: data register at +0, flag register at +0x18 (bit 5: transmit FIFO full)

fn putc(c: u8) void {
    switch (arch) {
        .riscv32, .riscv64 => @import("rv.zig").putc(c),
        .thumb => {
            const fr: *volatile u32 = @ptrFromInt(stellaris_uart0 + 0x18);
            const dr: *volatile u32 = @ptrFromInt(stellaris_uart0);
            while (fr.* & 0x20 != 0) {}
            dr.* = c;
        },
        .avr => @import("avr.zig").putc(c),
        else => unreachable,
    }
}
fn puts(s: []const u8) void {
    for (s) |c| putc(c);
}
fn hexByte(v: u8) void {
    const digits = "0123456789abcdef";
    putc(digits[v >> 4]);
    putc(digits[v & 15]);
}

fn finish() noreturn {
    switch (arch) {
        .riscv32, .riscv64 => @import("rv.zig").exit(0),
        .avr => @import("avr.zig").sleepForever(),
        else => while (true) {},
    }
}

// ---- the SPI driver, with its pins wired back to itself (MISO = MOSI) ----
var wire: bool = false;
const Loop = struct {
    pub fn sck(_: Loop, _: bool) void {}
    pub fn mosi(_: Loop, l: bool) void {
        wire = l;
    }
    pub fn miso(_: Loop) bool {
        return wire;
    }
    pub fn cs(_: Loop, _: bool) void {}
    pub fn delay(_: Loop) void {}
};

pub fn main() void {
    if (arch == .avr) @import("avr.zig").serialInit();
    puts("hello from ");
    puts(@tagName(arch));
    puts("\n");
    var spi = bus.Spi(Loop){ .pins = .{} };
    puts("spi loopback: ");
    hexByte(spi.transfer(0xA5));
    puts("\n");
    finish();
}
