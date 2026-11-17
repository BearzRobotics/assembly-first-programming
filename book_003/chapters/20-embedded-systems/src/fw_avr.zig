//! The AVR firmware: serial output, a GPIO pin, a timer, and variables that must be copied out of flash or cleared.
const avr = @import("avr.zig");
comptime {
    _ = @import("start_avr.zig");
}

var greeting: [10]u8 = "fw-avr up\n".*; // .data: the initial bytes live in flash, the working copy in RAM
var blinks: u8 = 0; // .bss: must start at zero

pub fn main() void {
    avr.serialInit();
    avr.puts(&greeting);
    avr.timerInit();
    avr.wr(avr.DDRB, 1 << 5); // pin 13 (PB5, the board's LED) is an output
    while (blinks < 3) : (blinks += 1) {
        avr.wr(avr.PORTB, 1 << 5); // high
        avr.delayMs(100);
        avr.wr(avr.PORTB, 0); // low
        avr.delayMs(100);
    }
    avr.puts("fw-avr done\n");
    avr.sleepForever();
}
