//! The ATmega328P's peripherals as the program sees them: registers at fixed data-space addresses (from the data sheet, section 36).
inline fn reg(addr: u16) *volatile u8 {
    return @ptrFromInt(addr);
}
// USART0
pub const UCSR0A = 0xC0;
pub const UCSR0B = 0xC1;
pub const UCSR0C = 0xC2;
pub const UBRR0L = 0xC4;
pub const UBRR0H = 0xC5;
pub const UDR0 = 0xC6;
// GPIO port B (pin 13 of the Uno, the LED, is bit 5), Timer/Counter 1 (16 bits)
pub const DDRB = 0x24;
pub const PORTB = 0x25;
pub const TIFR1 = 0x36;
pub const TCCR1B = 0x81;
pub const OCR1AH = 0x89;
pub const OCR1AL = 0x88;

pub fn rd(addr: u16) u8 {
    return reg(addr).*;
}
pub fn wr(addr: u16, v: u8) void {
    reg(addr).* = v;
}

pub fn serialInit() void {
    serialInitWith(103); // 16 MHz / (16 * 9600) - 1 = 103.17
}
pub fn serialInitWith(ubrr: u16) void {
    reg(UBRR0H).* = @intCast(ubrr >> 8);
    reg(UBRR0L).* = @truncate(ubrr);
    reg(UCSR0C).* = 0x06; // 8 data bits, no parity, 1 stop bit
    reg(UCSR0B).* = 1 << 3; // transmitter enable
}
pub fn putc(c: u8) void {
    while (reg(UCSR0A).* & (1 << 5) == 0) {} // UDRE0: data register empty
    reg(UDR0).* = c;
}
pub fn puts(s: []const u8) void {
    for (s) |c| putc(c);
}

/// Timer 1 in CTC mode with a clock of F_CPU/64 and OCR1A = 249: the compare-match flag is set every 250 * 64 / 16 MHz = 1 ms.
pub fn timerInit() void {
    reg(OCR1AH).* = 0;
    reg(OCR1AL).* = 249;
    reg(TCCR1B).* = (1 << 3) | 0x03; // WGM12 (CTC) and CS11:CS10 = 011 (clock / 64)
    reg(TIFR1).* = 1 << 1; // clear OCF1A by writing a one
}
pub fn delayMs(ms: u16) void {
    var n = ms;
    while (n != 0) : (n -= 1) {
        while (reg(TIFR1).* & (1 << 1) == 0) {}
        reg(TIFR1).* = 1 << 1;
    }
}
pub fn sleepForever() noreturn {
    asm volatile ("cli"); // simavr (and a real board you want asleep) stops here: sleep with interrupts off
    while (true) asm volatile ("sleep");
}
