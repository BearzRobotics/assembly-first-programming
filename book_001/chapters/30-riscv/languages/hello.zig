// hello.zig - the same greeting in Zig. zig build-exe -target riscv64-freestanding -mcpu generic_rv64+m -mcmodel medany -O ReleaseSmall -T ../virt.ld hello.zig
const uart: [*]volatile u8 = @ptrFromInt(0x10000000);
const finisher: *volatile u32 = @ptrFromInt(0x100000);

fn putChar(c: u8) void {
    while (uart[5] & 0x20 == 0) {}
    uart[0] = c;
}

export fn main() noreturn {
    for ("Hello from Zig on RISC-V!\n") |c| putChar(c);
    finisher.* = 0x5555;
    while (true) {}
}

export fn _start() linksection(".text.start") callconv(.naked) noreturn {
    asm volatile (
        \\la sp, __stack_top
        \\call main
    );
}
