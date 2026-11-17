//! The processor and the devices: port I/O, the serial port, the exit device, CPUID, the control registers.
//! Each primitive is one instruction; Zig has no builtin for them, so each is a line of inline assembly.
const std = @import("std");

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

// ---- the serial port: an 8250/16550 UART at I/O port 0x3F8 ("COM1") ----
const COM1: u16 = 0x3F8;
pub fn serialInit() void {
    outb(COM1 + 1, 0x00); // no interrupts
    outb(COM1 + 3, 0x80); // DLAB on: the next two registers are the baud divisor
    outb(COM1 + 0, 0x01); // divisor 1 = 115200 baud
    outb(COM1 + 1, 0x00);
    outb(COM1 + 3, 0x03); // 8 data bits, no parity, one stop bit; DLAB off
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
    var buf: [200]u8 = undefined;
    puts(std.fmt.bufPrint(&buf, fmt, args) catch "<line too long>\n");
}

/// The isa-debug-exit device (`-device isa-debug-exit,iobase=0xf4,iosize=0x04`): QEMU exits with status (code << 1) | 1.
pub fn exit(code: u8) noreturn {
    outb(0xF4, code);
    while (true) asm volatile ("hlt");
}

// ---- control registers ----
pub fn readCr0() u32 {
    return asm volatile ("mov %%cr0, %[r]"
        : [r] "=r" (-> u32),
    );
}
pub fn writeCr0(v: u32) void {
    asm volatile ("mov %[v], %%cr0"
        :
        : [v] "r" (v),
        : .{ .memory = true });
}
pub fn readCr2() u32 {
    return asm volatile ("mov %%cr2, %[r]"
        : [r] "=r" (-> u32),
    );
}
pub fn writeCr3(v: u32) void {
    asm volatile ("mov %[v], %%cr3"
        :
        : [v] "r" (v),
        : .{ .memory = true });
}
pub fn invlpg(addr: u32) void {
    asm volatile ("invlpg (%[a])"
        :
        : [a] "r" (addr),
        : .{ .memory = true });
}

pub const Cpuid = struct { eax: u32, ebx: u32, ecx: u32, edx: u32 };
pub fn cpuid(leaf: u32) Cpuid {
    var a: u32 = undefined;
    var b: u32 = undefined;
    var c: u32 = undefined;
    var d: u32 = undefined;
    asm volatile ("cpuid"
        : [a] "={eax}" (a),
          [b] "={ebx}" (b),
          [c] "={ecx}" (c),
          [d] "={edx}" (d),
        : [leaf] "{eax}" (leaf),
          [sub] "{ecx}" (@as(u32, 0)),
    );
    return .{ .eax = a, .ebx = b, .ecx = c, .edx = d };
}
pub fn vendor() [12]u8 {
    const r = cpuid(0);
    var out: [12]u8 = undefined;
    @memcpy(out[0..4], std.mem.asBytes(&r.ebx));
    @memcpy(out[4..8], std.mem.asBytes(&r.edx));
    @memcpy(out[8..12], std.mem.asBytes(&r.ecx));
    return out;
}
