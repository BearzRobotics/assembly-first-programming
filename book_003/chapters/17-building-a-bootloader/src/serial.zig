//! The first serial port (COM1, I/O ports 0x3F8..0x3FF), driven by hand. This is the only "device driver" the loader and the
//! kernel need: QEMU connects it to the terminal (-serial stdio), so a program with no screen can still print.
//! Port I/O needs the x86 instructions `in` and `out`; Zig has no syntax for them, so they are two lines of inline assembly.
const std = @import("std");

pub inline fn outb(port: u16, value: u8) void {
    asm volatile ("outb %[v], %[p]"
        :
        : [v] "{al}" (value),
          [p] "{dx}" (port),
    );
}

pub inline fn inb(port: u16) u8 {
    return asm volatile ("inb %[p], %[r]"
        : [r] "={al}" (-> u8),
        : [p] "{dx}" (port),
    );
}

const com1: u16 = 0x3F8;

pub fn init() void {
    outb(com1 + 1, 0x00); // no interrupts from the UART
    outb(com1 + 3, 0x80); // DLAB on: the next two writes set the baud-rate divisor
    outb(com1 + 0, 0x01); // divisor 1 = 115200 baud
    outb(com1 + 1, 0x00);
    outb(com1 + 3, 0x03); // 8 data bits, no parity, 1 stop bit; DLAB off
    outb(com1 + 2, 0xC7); // enable and clear the FIFOs
    outb(com1 + 4, 0x0B); // DTR, RTS, OUT2
}

pub fn writeByte(b: u8) void {
    while (inb(com1 + 5) & 0x20 == 0) {} // wait until the transmit holding register is empty
    outb(com1, b);
}

pub fn writeAll(s: []const u8) void {
    for (s) |c| {
        if (c == '\n') writeByte('\r'); // a terminal wants CR LF; the test strips the CRs again
        writeByte(c);
    }
}

pub fn print(comptime fmt: []const u8, args: anytype) void {
    var buf: [512]u8 = undefined;
    const s = std.fmt.bufPrint(&buf, fmt, args) catch "(message too long)\n";
    writeAll(s);
}

/// QEMU's `isa-debug-exit` device: writing a byte to its port ends the emulator with status (value << 1) | 1.
/// It exists only in the emulator, which is exactly why the tests can use it.
pub fn qemuExit(code: u8) noreturn {
    outb(0xF4, code);
    while (true) asm volatile ("hlt");
}
