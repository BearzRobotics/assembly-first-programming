//! Independent challenge: summarize the BIOS memory map by type: how many ranges, how many KiB, and the highest usable address.
//! Build:  zig build -Dkernel=../../exercises/solutions/ch17/challenge_memsum.zig --prefix out/memsum
const std = @import("std");
const bootinfo = @import("bootinfo");
const serial = @import("serial");

pub const panic = std.debug.FullPanic(fail);

fn fail(msg: []const u8, _: ?usize) noreturn {
    serial.print("kernel: panic: {s}\n", .{msg});
    serial.qemuExit(0x7F);
}

const Kind = struct { id: u32, name: []const u8 };
const kinds = [_]Kind{
    .{ .id = bootinfo.MemEntry.usable, .name = "usable" },
    .{ .id = bootinfo.MemEntry.reserved, .name = "reserved" },
    .{ .id = bootinfo.MemEntry.acpi_reclaimable, .name = "ACPI reclaimable" },
    .{ .id = bootinfo.MemEntry.acpi_nvs, .name = "ACPI NVS" },
    .{ .id = bootinfo.MemEntry.bad, .name = "bad" },
};

export fn kmain(info: *const bootinfo.BootInfo) callconv(.c) noreturn {
    serial.init();
    if (info.magic != bootinfo.magic) serial.qemuExit(0x7D);
    var highest: u64 = 0;
    for (kinds) |k| {
        var ranges: u32 = 0;
        var bytes: u64 = 0;
        for (info.entries()) |e| {
            if (e.kind != k.id) continue;
            ranges += 1;
            bytes += e.length;
            if (k.id == bootinfo.MemEntry.usable) highest = @max(highest, e.base + e.length - 1);
        }
        if (ranges > 0) serial.print("memsum: {s}: {d} ranges, {d} KiB\n", .{ k.name, ranges, bytes / 1024 });
    }
    serial.print("memsum: highest usable address {x}\n", .{highest});
    serial.qemuExit(0x10);
}
