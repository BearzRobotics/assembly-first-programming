//! Project 5, the reference kernel.  The boot interface is Multiboot 1 (QEMU's -kernel option); everything it prints goes to
//! the serial port, one line at a time, in a fixed vocabulary that the acceptance test (accept.py) checks.
const std = @import("std");
const config = @import("config");
const hw = @import("hw.zig");
const gdt = @import("gdt.zig");
const idt = @import("idt.zig");
const paging = @import("paging.zig");
const logic = @import("logic.zig");

comptime {
    _ = @import("start.zig");
}

extern var boot_magic: u32;
extern var boot_info: u32;

const MEMTEST_BASE: u32 = 0x0020_0000; // 2 MiB: above the kernel (1 MiB + a few KiB) and below the demand-paged region
const MEMTEST_LEN: u32 = 0x0010_0000;

pub export fn kmain() callconv(.c) void {
    hw.serialInit();
    hw.puts("bm: boot ok\n");
    hw.print("bm: multiboot magic=0x{x:0>8}\n", .{boot_magic});
    if (boot_magic != 0x2BADB002) hw.exit(4);

    // Processor: who made it, and what the control register says about the mode.
    hw.print("bm: cpu vendor={s}\n", .{hw.vendor()});
    const cr0 = hw.readCr0();
    hw.print("bm: cr0=0x{x:0>8} paging={s}\n", .{ cr0, if (cr0 & 0x8000_0000 != 0) "on" else "off" });

    // Memory: the Multiboot information structure (specification 0.6.96, section 3.3): flags at offset 0, the memory map's
    // length at 44 and address at 48; bit 6 of the flags says the map is valid.
    const mbi: [*]const u8 = @ptrFromInt(boot_info);
    const flags = std.mem.readInt(u32, mbi[0..4], .little);
    if (flags & (1 << 6) == 0) {
        hw.puts("bm: no memory map from the boot loader\n");
        hw.exit(5);
    }
    const map_len = std.mem.readInt(u32, mbi[44..48], .little);
    const map_addr = std.mem.readInt(u32, mbi[48..52], .little);
    const map = @as([*]const u8, @ptrFromInt(map_addr))[0..map_len];
    const s = logic.summarize(map, config.fault == .count_reserved);
    hw.print("bm: mem usable={d} KiB regions={d}\n", .{ s.usable_kib, s.regions });

    gdt.load();
    hw.print("bm: gdt loaded cs=0x{x:0>4} ds=0x{x:0>4}\n", .{ gdt.cs(), gdt.ds() });

    // Memory test: write an address-derived pattern, check it, write the complement, check again.  Only memory the
    // boot loader called usable.
    if (!logic.usable_range(map, MEMTEST_BASE, MEMTEST_LEN)) {
        hw.puts("bm: memtest range is not usable RAM\n");
        hw.exit(6);
    }
    if (memtest(MEMTEST_BASE, MEMTEST_LEN)) {
        hw.print("bm: memtest 0x{x:0>8}..0x{x:0>8} ok\n", .{ MEMTEST_BASE, MEMTEST_BASE + MEMTEST_LEN - 1 });
    } else {
        hw.puts("bm: memtest FAILED\n");
        hw.exit(7);
    }

    // Exceptions: install the IDT, then cause a divide error on purpose.
    if (config.fault != .no_idt) {
        idt.load();
        hw.puts("bm: idt loaded\n");
    } else {
        hw.puts("bm: idt loaded\n"); // the control kernel claims it, and does not
    }
    divide_by_zero();
    hw.puts("bm: recovered\n");

    // Paging: switch it on, then touch a page that is not mapped.
    const cr3 = paging.enable();
    hw.print("bm: paging on cr3=0x{x:0>8}\n", .{cr3});
    const probe: *volatile u32 = @ptrFromInt(paging.DEMAND_BASE);
    probe.* = 0xC0FFEE;
    if (probe.* == 0xC0FFEE) hw.puts("bm: paging ok\n") else hw.puts("bm: paging FAILED\n");

    hw.puts("bm: done\n");
    hw.exit(0);
}

fn memtest(base: u32, len: u32) bool {
    const words: [*]volatile u32 = @ptrFromInt(base);
    const n = len / 4;
    var i: u32 = 0;
    while (i < n) : (i += 1) words[i] = i *% 0x9E3779B1;
    i = 0;
    while (i < n) : (i += 1) if (words[i] != i *% 0x9E3779B1) return false;
    i = 0;
    while (i < n) : (i += 1) words[i] = ~(i *% 0x9E3779B1);
    i = 0;
    while (i < n) : (i += 1) if (words[i] != ~(i *% 0x9E3779B1)) return false;
    return true;
}

/// `div %ecx` with ECX = 0: the processor raises exception 0.  The handler steps over these exact two bytes (F7 F1).
fn divide_by_zero() void {
    asm volatile (
        \\xorl %%ecx, %%ecx
        \\movl $1, %%eax
        \\xorl %%edx, %%edx
        \\divl %%ecx
        ::: .{ .eax = true, .ecx = true, .edx = true });
}

pub const panic = std.debug.FullPanic(panicImpl);
fn panicImpl(msg: []const u8, _: ?usize) noreturn {
    hw.print("bm: panic: {s}\n", .{msg});
    hw.exit(9);
}
