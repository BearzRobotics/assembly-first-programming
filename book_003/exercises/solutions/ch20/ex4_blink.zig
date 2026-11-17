//! Exercise 4: blink the LED 250 ms on, 750 ms off, twice (a 25% duty cycle at 1 Hz), then stop. Timer 1 gives the 1 ms ticks.
const ch20 = @import("ch20");
const avr = ch20.avr;
comptime {
    _ = ch20.start_avr;
}

pub fn main() void {
    avr.timerInit();
    avr.wr(avr.DDRB, 1 << 5);
    var n: u8 = 0;
    while (n < 2) : (n += 1) {
        avr.wr(avr.PORTB, 1 << 5);
        avr.delayMs(250);
        avr.wr(avr.PORTB, 0);
        avr.delayMs(750);
    }
    avr.sleepForever();
}
