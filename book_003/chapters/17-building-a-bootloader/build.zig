const std = @import("std");

pub fn build(b: *std.Build) void {
    const optimize: std.builtin.OptimizeMode = .ReleaseSafe; // bounds and overflow checks stay on: a bug becomes a panic, not silent damage

    // Freestanding x86-64: no operating system under the program. No red zone (an interrupt would trample it), no SSE
    // (nobody has enabled the SIMD state yet), and no libc.
    const target = b.resolveTargetQuery(.{
        .cpu_arch = .x86_64,
        .os_tag = .freestanding,
        .abi = .none,
        .cpu_features_sub = std.Target.x86.featureSet(&.{ .mmx, .sse, .sse2, .avx, .avx2 }),
        .cpu_features_add = std.Target.x86.featureSet(&.{.soft_float}),
    });

    const bootinfo = b.createModule(.{ .root_source_file = b.path("src/bootinfo.zig"), .target = target, .optimize = optimize });
    const serial = b.createModule(.{ .root_source_file = b.path("src/serial.zig"), .target = target, .optimize = optimize });

    const cmdline = b.createModule(.{ .root_source_file = b.path("src/cmdline.zig"), .target = target, .optimize = optimize });
    // -Dkernel=PATH builds a different kernel (the exercises do); -Dprefix is zig build's own --prefix
    const kernel_src = b.option([]const u8, "kernel", "kernel source file (default kernel/main.zig)") orelse "kernel/main.zig";
    const loader = addProgram(b, "loader", "loader/main.zig", "loader/link.ld", target, optimize, bootinfo, serial, cmdline, false);
    const kernel = addProgram(b, "kernel", kernel_src, "kernel/link.ld", target, optimize, bootinfo, serial, cmdline, false);

    // the loader goes into the disk as a flat file (no ELF header: entry.s jumps to its first byte)
    const loader_bin = loader.addObjCopy(.{ .format = .binary });
    b.getInstallStep().dependOn(&b.addInstallFileWithDir(loader_bin.getOutput(), .bin, "loader.bin").step);
    b.installArtifact(loader);
    b.installArtifact(kernel); // with debug information: gdb reads this one
    // the copy that goes on the disk is built again with strip = true: the same code, no debug sections, because the
    // loader only reads 96 KiB. (`zig objcopy --strip-debug` on an ELF file said "unimplemented" in Zig 0.17.1.)
    const kernel_disk = addProgram(b, "kernel.disk", kernel_src, "kernel/link.ld", target, optimize, bootinfo, serial, cmdline, true);
    b.installArtifact(kernel_disk);

    // the UEFI application: a PE32+ file the firmware loads (UEFI is its own target: x86_64-uefi)
    const uefi_target = b.resolveTargetQuery(.{ .cpu_arch = .x86_64, .os_tag = .uefi, .abi = .msvc });
    const uefi_exe = b.addExecutable(.{
        .name = "bootx64",
        .root_module = b.createModule(.{ .root_source_file = b.path("uefi/main.zig"), .target = uefi_target, .optimize = optimize }),
    });
    b.installArtifact(uefi_exe);

    // host-side unit test of the boot-information layout
    const host = b.standardTargetOptions(.{});
    const test_step = b.step("test", "Run the unit tests (on the host: they need no emulator)");
    for ([_][]const u8{ "src/bootinfo.zig", "src/cmdline.zig" }) |file| {
        const t = b.addTest(.{ .root_module = b.createModule(.{ .root_source_file = b.path(file), .target = host }) });
        test_step.dependOn(&b.addRunArtifact(t).step);
    }
}

fn addProgram(
    b: *std.Build,
    name: []const u8,
    src: []const u8,
    script: []const u8,
    target: std.Build.ResolvedTarget,
    optimize: std.builtin.OptimizeMode,
    bootinfo: *std.Build.Module,
    serial: *std.Build.Module,
    cmdline: *std.Build.Module,
    strip: bool,
) *std.Build.Step.Compile {
    const mod = b.createModule(.{
        .root_source_file = b.path(src),
        .target = target,
        .optimize = optimize,
        .red_zone = false,
        .single_threaded = true,
        .strip = strip,
        .unwind_tables = .none,
        .code_model = .kernel,
        .imports = &.{
            .{ .name = "bootinfo", .module = bootinfo },
            .{ .name = "serial", .module = serial },
            .{ .name = "cmdline", .module = cmdline },
        },
    });
    const exe = b.addExecutable(.{ .name = name, .root_module = mod });
    exe.setLinkerScript(b.path(script));
    exe.entry = .disabled;
    return exe;
}
