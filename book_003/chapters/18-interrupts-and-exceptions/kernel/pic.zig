//! The two 8259 interrupt controllers and the 8254 timer: the "classic PC" hardware every x86 machine (and QEMU) still has.
//! The controllers deliver hardware interrupt requests (IRQs) as vectors; by default they use 8..15, which collide with the
//! processor's own exceptions, so the first job is to remap them to 32..47.
const cpu = @import("cpu");

const pic1_cmd = 0x20;
const pic1_data = 0x21;
const pic2_cmd = 0xA0;
const pic2_data = 0xA1;
pub const first_vector = 32;

pub fn init(mask1: u8, mask2: u8) void {
    cpu.outb(pic1_cmd, 0x11); // ICW1: initialize, expect ICW4
    cpu.outb(pic2_cmd, 0x11);
    cpu.outb(pic1_data, first_vector); // ICW2: vector offsets
    cpu.outb(pic2_data, first_vector + 8);
    cpu.outb(pic1_data, 4); // ICW3: the second controller hangs off IRQ 2
    cpu.outb(pic2_data, 2);
    cpu.outb(pic1_data, 0x01); // ICW4: 8086 mode
    cpu.outb(pic2_data, 0x01);
    cpu.outb(pic1_data, mask1); // a 1 bit masks (blocks) that IRQ
    cpu.outb(pic2_data, mask2);
}

/// End of interrupt: without it the controller delivers no further interrupt of this or lower priority.
pub fn eoi(irq: u8) void {
    if (irq >= 8) cpu.outb(pic2_cmd, 0x20);
    cpu.outb(pic1_cmd, 0x20);
}

/// Program timer channel 0 to fire `hz` times a second (its input clock is 1,193,182 Hz).
pub fn startTimer(hz: u32) void {
    const divisor: u16 = @intCast(1193182 / hz);
    cpu.outb(0x43, 0x34); // channel 0, low then high byte, mode 2 (rate generator)
    cpu.outb(0x40, @truncate(divisor));
    cpu.outb(0x40, @truncate(divisor >> 8));
}
