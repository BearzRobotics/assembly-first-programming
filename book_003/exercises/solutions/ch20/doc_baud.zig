//! Documentation exercise: send one line at the baud rate the data sheet's formula gives for UBRR = 103 (9600 baud) or UBRR = 51 (19200).
//! The register value comes from the build (`zig build -Dubrr=51`), so one source makes both firmwares.
const ch20 = @import("ch20");
const cfg = @import("cfg");
const avr = ch20.avr;
comptime {
    _ = ch20.start_avr;
}

pub fn main() void {
    avr.serialInitWith(cfg.ubrr);
    for ("0123456789\n") |c| avr.putc(c);
    avr.sleepForever();
}
