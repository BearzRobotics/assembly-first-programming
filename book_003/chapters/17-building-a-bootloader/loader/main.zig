//! The loader: Zig code running in 64-bit long mode at 0x8E00. entry.s got us here with a stack, identity-mapped memory,
//! the BIOS memory map at 0x6000 and the kernel file (an ELF executable) at 0x20000.
const std = @import("std");
const bootinfo = @import("bootinfo");
const serial = @import("serial");
const elf = std.elf;

const mmap_table: usize = 0x6000; // u32 count, then 24-byte entries at +16
const cmdline_addr: usize = 0x7000;
const kernel_file: usize = 0x20000;
const kernel_file_max: usize = 192 * 512;

extern var __bss_start: u8;
extern var __bss_end: u8;

pub const panic = std.debug.FullPanic(fail);

fn fail(msg: []const u8, _: ?usize) noreturn {
    serial.print("loader: panic: {s}\n", .{msg});
    serial.qemuExit(0x7F);
}

fn die(comptime fmt: []const u8, args: anytype) noreturn {
    serial.print("loader: " ++ fmt ++ "\n", args);
    serial.qemuExit(0x7E);
}

export fn _start() linksection(".text._start") callconv(.c) noreturn {
    const bss_len = @intFromPtr(&__bss_end) - @intFromPtr(&__bss_start);
    @memset(@as([*]u8, @ptrCast(&__bss_start))[0..bss_len], 0);
    main();
}

var info: bootinfo.BootInfo = undefined;

fn main() noreturn {
    serial.init();
    serial.print("loader: running in long mode\n", .{});

    const count = @as(*const u32, @ptrFromInt(mmap_table)).*;
    const entries: [*]const bootinfo.MemEntry = @ptrFromInt(mmap_table + 16);
    var usable: u64 = 0;
    for (entries[0..count]) |e| {
        if (e.kind == bootinfo.MemEntry.usable) usable += e.length;
    }
    serial.print("loader: BIOS memory map has {d} entries, {d} KiB usable\n", .{ count, usable / 1024 });

    const entry = loadKernel(&info);
    info.magic = bootinfo.magic;
    info.version = 1;
    info.mmap_count = count;
    info.mmap = mmap_table + 16;
    info.cmdline = cmdline_addr;
    serial.print("loader: kernel at {x}..{x}, entry {x}\n", .{ info.kernel_phys_start, info.kernel_phys_end, entry });
    serial.print("loader: jumping to the kernel\n", .{});

    // The System V calling convention: the first argument is in rdi. `call`, not `jmp`, keeps the stack aligned the way
    // a function expects; the kernel never returns.
    const kernel: *const fn (*const bootinfo.BootInfo) callconv(.c) noreturn = @ptrFromInt(entry);
    kernel(&info);
}

/// Copy every PT_LOAD segment of the ELF file at `kernel_file` to its physical address; return the entry point.
fn loadKernel(out: *bootinfo.BootInfo) usize {
    const base: [*]const u8 = @ptrFromInt(kernel_file);
    const eh: *const elf.Elf64.Ehdr = @ptrCast(@alignCast(base));
    if (!std.mem.eql(u8, &eh.ident.magic, elf.MAGIC)) die("the kernel file is not an ELF file", .{});
    if (eh.ident.class != .@"64") die("the kernel is not a 64-bit ELF file", .{});
    if (eh.machine != .X86_64) die("the kernel is not for x86-64", .{});

    var lo: u64 = std.math.maxInt(u64);
    var hi: u64 = 0;
    const ph: [*]const elf.Elf64.Phdr = @ptrCast(@alignCast(base + eh.phoff));
    for (ph[0..eh.phnum]) |p| {
        if (p.type != .LOAD) continue;
        if (p.offset + p.filesz > kernel_file_max) die("segment outside the {d} bytes that were read", .{kernel_file_max});
        const dst: [*]u8 = @ptrFromInt(p.paddr);
        @memcpy(dst[0..p.filesz], base[p.offset..][0..p.filesz]);
        @memset(dst[p.filesz..p.memsz], 0); // .bss: the file has no bytes for it
        serial.print("loader:   segment {x} +{d} (file {d} bytes)\n", .{ p.paddr, p.memsz, p.filesz });
        lo = @min(lo, p.paddr);
        hi = @max(hi, p.paddr + p.memsz);
    }
    out.kernel_phys_start = lo;
    out.kernel_phys_end = hi;
    return eh.entry;
}
