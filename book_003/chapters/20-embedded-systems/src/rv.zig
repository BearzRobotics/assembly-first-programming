//! The "virt" machine of QEMU's RISC-V port: an ns16550 UART, a power-off (test finisher) device, a timer (the CLINT), and CSRs.
const std = @import("std");

const UART_BASE: usize = 0x1000_0000; // ns16550: byte-wide registers at consecutive addresses
const FINISHER: usize = 0x10_0000; // sifive_test: write 0x5555 to power off ("pass"), (code << 16) | 0x3333 to fail
const MTIME: usize = 0x0200_BFF8; // CLINT: a 64-bit counter that counts at the timebase frequency
pub const TIMEBASE_HZ: u64 = 10_000_000; // "timebase-frequency" in the virt machine's device tree

inline fn reg8(addr: usize) *volatile u8 {
    return @ptrFromInt(addr);
}

pub fn putc(c: u8) void {
    while (reg8(UART_BASE + 5).* & 0x20 == 0) {} // line status register, bit 5: transmitter holding register empty
    reg8(UART_BASE).* = c;
}
pub fn puts(s: []const u8) void {
    for (s) |c| putc(c);
}
pub fn print(comptime fmt: []const u8, args: anytype) void {
    var buf: [256]u8 = undefined;
    puts(std.fmt.bufPrint(&buf, fmt, args) catch "<print: line too long>\n");
}

pub fn exit(code: u8) noreturn {
    const v: u32 = if (code == 0) 0x5555 else (@as(u32, code) << 16) | 0x3333;
    @as(*volatile u32, @ptrFromInt(FINISHER)).* = v;
    while (true) asm volatile ("wfi");
}

pub fn mtime() u64 {
    return @as(*volatile u64, @ptrFromInt(MTIME)).*; // one 64-bit load on rv64
}

/// Wait at least `ticks` timer ticks (busy waiting: Chapter 18 shows the interrupt-driven way).
pub fn delayTicks(ticks: u64) void {
    const start = mtime();
    while (mtime() - start < ticks) {}
}

pub inline fn csrr(comptime name: []const u8) usize {
    return asm volatile ("csrr %[r], " ++ name
        : [r] "=r" (-> usize),
    );
}
