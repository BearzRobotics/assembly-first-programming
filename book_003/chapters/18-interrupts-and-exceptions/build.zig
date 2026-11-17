const std = @import("std");

// Chapter 18 builds only a kernel; the boot sector, the entry code and the loader are Chapter 17's.
//   zig build                      the kernel (kernel/main.zig)
//   zig build -Dkernel=PATH        a different main file (the exercises); it can import "isr", "idt", "gdt", "pic", "cpu", "serial", ...
//   zig build -Dforget_addrsp      the deliberately broken kernel of section 18.9 (the stub forgets to drop vector and error code)
pub fn build(b: *std.Build) void {
    const optimize: std.builtin.OptimizeMode = .ReleaseSafe;
    const target = b.resolveTargetQuery(.{
        .cpu_arch = .x86_64,
        .os_tag = .freestanding,
        .abi = .none,
        .cpu_features_sub = std.Target.x86.featureSet(&.{ .mmx, .sse, .sse2, .avx, .avx2 }),
        .cpu_features_add = std.Target.x86.featureSet(&.{.soft_float}),
    });
    const ch17 = "../17-building-a-bootloader/";
    const kernel_src = b.option([]const u8, "kernel", "kernel main file (default kernel/main.zig)") orelse "kernel/main.zig";
    const options = b.addOptions();
    options.addOption(bool, "forget_addrsp", b.option(bool, "forget_addrsp", "build the broken stub of section 18.9") orelse false);

    for ([_]struct { name: []const u8, strip: bool }{ .{ .name = "kernel", .strip = false }, .{ .name = "kernel.disk", .strip = true } }) |k| {
        const mk = struct {
            fn module(bb: *std.Build, path: []const u8, t: std.Build.ResolvedTarget, o: std.builtin.OptimizeMode) *std.Build.Module {
                return bb.createModule(.{ .root_source_file = bb.path(path), .target = t, .optimize = o, .red_zone = false });
            }
        };
        const bootinfo = mk.module(b, ch17 ++ "src/bootinfo.zig", target, optimize);
        const serial = mk.module(b, ch17 ++ "src/serial.zig", target, optimize);
        const cmdline = mk.module(b, ch17 ++ "src/cmdline.zig", target, optimize);
        const cpu = mk.module(b, "kernel/cpu.zig", target, optimize);
        cpu.addImport("serial", serial);
        const gdt = mk.module(b, "kernel/gdt.zig", target, optimize);
        gdt.addImport("cpu", cpu);
        const isr = mk.module(b, "kernel/isr.zig", target, optimize);
        isr.addImport("config", options.createModule());
        const idt = mk.module(b, "kernel/idt.zig", target, optimize);
        idt.addImport("cpu", cpu);
        idt.addImport("gdt", gdt);
        idt.addImport("isr", isr);
        const pic = mk.module(b, "kernel/pic.zig", target, optimize);
        pic.addImport("cpu", cpu);

        const root = b.createModule(.{
            .root_source_file = b.path(kernel_src),
            .target = target,
            .optimize = optimize,
            .red_zone = false,
            .single_threaded = true,
            .strip = k.strip,
            .unwind_tables = .none,
            .code_model = .kernel,
        });
        for ([_]struct { []const u8, *std.Build.Module }{
            .{ "bootinfo", bootinfo }, .{ "serial", serial }, .{ "cmdline", cmdline }, .{ "cpu", cpu },
            .{ "gdt", gdt },           .{ "idt", idt },       .{ "isr", isr },         .{ "pic", pic },
        }) |imp| root.addImport(imp[0], imp[1]);
        const exe = b.addExecutable(.{ .name = k.name, .root_module = root });
        exe.setLinkerScript(b.path(ch17 ++ "kernel/link.ld"));
        exe.entry = .disabled;
        b.installArtifact(exe);
    }
}
