//! The smallest kernel: it proves that the loader handed over control and the boot information.
const std = @import("std");
const bootinfo = @import("bootinfo");
const serial = @import("serial");
const cmdline = @import("cmdline");

pub const panic = std.debug.FullPanic(fail);

fn fail(msg: []const u8, _: ?usize) noreturn {
    serial.print("kernel: panic: {s}\n", .{msg});
    serial.qemuExit(0x7F);
}

fn kindName(kind: u32) []const u8 {
    return switch (kind) {
        bootinfo.MemEntry.usable => "usable",
        bootinfo.MemEntry.reserved => "reserved",
        bootinfo.MemEntry.acpi_reclaimable => "ACPI reclaimable",
        bootinfo.MemEntry.acpi_nvs => "ACPI NVS",
        bootinfo.MemEntry.bad => "bad",
        else => "unknown",
    };
}

export fn kmain(info: *const bootinfo.BootInfo) callconv(.c) noreturn {
    serial.init();
    if (info.magic != bootinfo.magic) {
        serial.print("kernel: bad boot-information magic {x}\n", .{info.magic});
        serial.qemuExit(0x7D);
    }
    serial.print("kernel: hello from the kernel\n", .{});
    if (cmdline.get(info.commandLine(), "scenario")) |name| serial.print("kernel: scenario {s}\n", .{name});
    serial.print("kernel: boot information version {d}, command line \"{s}\"\n", .{ info.version, info.commandLine() });
    serial.print("kernel: the BIOS memory map has {d} entries:\n", .{info.mmap_count});
    var usable: u64 = 0;
    for (info.entries()) |e| {
        serial.print("kernel:   {x:0>8} +{x:0>8} {s}\n", .{ e.base, e.length, kindName(e.kind) });
        if (e.kind == bootinfo.MemEntry.usable) usable += e.length;
    }
    serial.print("kernel: {d} KiB usable\n", .{usable / 1024});
    serial.qemuExit(0x10);
}
