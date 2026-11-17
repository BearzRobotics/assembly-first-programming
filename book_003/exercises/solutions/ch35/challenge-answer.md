# Independent challenge: interrupts from a device

`challenge.patch` adds a timer.  Three things were needed that exceptions did not need:

1. The two 8259 interrupt controllers deliver IRQ 0-7 as vectors 8-15 after reset, which collide with the processor's own exceptions
   (vector 8 is the double fault).  They are re-initialised (ICW1 to ICW4) so that IRQ 0 arrives as vector 32; every IRQ except the
   timer is masked.
2. The programmable interval timer (channel 0, mode 2) is given the divisor 11932: 1,193,182 Hz / 11,932 = 100 interrupts a second.
3. The IDT and the stub table grow from 32 to 48 vectors, the dispatcher answers vector 32 by counting and sending the
   end-of-interrupt command (`outb 0x20, 0x20`: without it the controller never delivers another one), and the kernel executes `sti`
   (interrupts were off since the first instruction) and sleeps in `hlt` until five ticks have been counted.

The output gains `bm: timer 5 ticks`; the acceptance test still passes.

```values
timer_line = bm: timer 5 ticks
accepted = yes
```
