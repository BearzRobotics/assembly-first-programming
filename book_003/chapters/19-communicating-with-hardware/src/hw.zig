//! Hardware access for the x86 guests: port I/O, memory-mapped I/O, the serial port, the exit device, a few registers.
const std = @import("std");

// ---- port I/O: the IN and OUT instructions (Zig has no builtin for them: inline assembly, one instruction each) ----
pub inline fn outb(port: u16, v: u8) void {
    asm volatile ("outb %[v], %[p]"
        :
        : [v] "{al}" (v),
          [p] "{dx}" (port),
    );
}
pub inline fn inb(port: u16) u8 {
    return asm volatile ("inb %[p], %[r]"
        : [r] "={al}" (-> u8),
        : [p] "{dx}" (port),
    );
}
pub inline fn outw(port: u16, v: u16) void {
    asm volatile ("outw %[v], %[p]"
        :
        : [v] "{ax}" (v),
          [p] "{dx}" (port),
    );
}
pub inline fn inw(port: u16) u16 {
    return asm volatile ("inw %[p], %[r]"
        : [r] "={ax}" (-> u16),
        : [p] "{dx}" (port),
    );
}
pub inline fn outl(port: u16, v: u32) void {
    asm volatile ("outl %[v], %[p]"
        :
        : [v] "{eax}" (v),
          [p] "{dx}" (port),
    );
}
pub inline fn inl(port: u16) u32 {
    return asm volatile ("inl %[p], %[r]"
        : [r] "={eax}" (-> u32),
        : [p] "{dx}" (port),
    );
}

// ---- memory-mapped I/O: ordinary loads and stores, but through a pointer the compiler may not optimize away ----
pub inline fn read32(addr: usize) u32 {
    const p: *volatile u32 = @ptrFromInt(addr);
    return p.*;
}
pub inline fn write32(addr: usize, v: u32) void {
    const p: *volatile u32 = @ptrFromInt(addr);
    p.* = v;
}
pub inline fn read8(addr: usize) u8 {
    const p: *volatile u8 = @ptrFromInt(addr);
    return p.*;
}

/// A compiler barrier: nothing is moved across it. (On x86 the processor itself keeps stores in order; see section 19.8.)
pub inline fn compilerBarrier() void {
    asm volatile ("" ::: .{ .memory = true });
}

// ---- the serial port (an 8250/16550 UART at I/O port 0x3F8, "COM1") ----
const COM1: u16 = 0x3F8;
pub fn serialInit() void {
    outb(COM1 + 1, 0x00); // no interrupts
    outb(COM1 + 3, 0x80); // DLAB on: the next two registers are the divisor
    outb(COM1 + 0, 0x01); // divisor 1 = 115200 baud
    outb(COM1 + 1, 0x00);
    outb(COM1 + 3, 0x03); // 8 bits, no parity, one stop bit; DLAB off
    outb(COM1 + 2, 0xC7); // FIFO on
}
pub fn putc(c: u8) void {
    while (inb(COM1 + 5) & 0x20 == 0) {} // line status register, bit 5: transmit holding register empty
    outb(COM1, c);
}
pub fn puts(s: []const u8) void {
    for (s) |c| putc(c);
}
pub fn print(comptime fmt: []const u8, args: anytype) void {
    var buf: [256]u8 = undefined;
    puts(std.fmt.bufPrint(&buf, fmt, args) catch "<print: line too long>\n");
}

/// The isa-debug-exit device (`-device isa-debug-exit,iobase=0xf4,iosize=0x04`): QEMU exits with status (code << 1) | 1.
pub fn exit(code: u8) noreturn {
    outb(0xF4, code);
    while (true) asm volatile ("hlt");
}

// ---- processor registers ----
pub fn readCr0() u32 {
    return asm volatile ("mov %%cr0, %[r]"
        : [r] "=r" (-> u32),
    );
}
/// RDMSR: read a model-specific register (the number goes in ECX, the 64-bit value comes back in EDX:EAX).
pub fn readMsr(msr: u32) u64 {
    var lo: u32 = undefined;
    var hi: u32 = undefined;
    asm volatile ("rdmsr"
        : [lo] "={eax}" (lo),
          [hi] "={edx}" (hi),
        : [msr] "{ecx}" (msr),
    );
    return @as(u64, hi) << 32 | lo;
}
pub fn cpuidVendor() [12]u8 {
    var b: u32 = undefined;
    var c: u32 = undefined;
    var d: u32 = undefined;
    asm volatile ("cpuid"
        : [b] "={ebx}" (b),
          [c] "={ecx}" (c),
          [d] "={edx}" (d),
        : [a] "{eax}" (@as(u32, 0)),
        : .{ .eax = true });
    var out: [12]u8 = undefined;
    @memcpy(out[0..4], std.mem.asBytes(&b));
    @memcpy(out[4..8], std.mem.asBytes(&d));
    @memcpy(out[8..12], std.mem.asBytes(&c));
    return out;
}
