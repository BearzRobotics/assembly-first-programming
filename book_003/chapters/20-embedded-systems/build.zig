const std = @import("std");

pub fn build(b: *std.Build) void {
    // ---- the RISC-V firmware (runs under QEMU's virt machine) ----
    const rv64 = b.resolveTargetQuery(.{
        .cpu_arch = .riscv64,
        .os_tag = .freestanding,
        .abi = .none,
        .cpu_features_sub = std.Target.riscv.featureSet(&.{ .f, .d }), // floating point is off until software turns it on
    });
    inline for (.{ .{ "fw-rv64", true }, .{ "fw-rv64-nobss", false } }) |v| {
        const opts = b.addOptions();
        opts.addOption(bool, "clear_bss", v[1]);
        opts.addOption(bool, "dirty_ram", true);
        const mod = b.createModule(.{
            .root_source_file = b.path("src/fw_rv.zig"),
            .target = rv64,
            .optimize = .ReleaseSmall,
            .single_threaded = true,
            .code_model = .medium,
            .strip = false, // keep the symbol table: the debugger and `nm` need it
        });
        mod.addOptions("config", opts);
        const exe = b.addExecutable(.{ .name = v[0] ++ ".elf", .root_module = mod });
        exe.setLinkerScript(b.path("rv.ld"));
        b.installArtifact(exe);
    }

    // ---- the AVR firmware (ATmega328P; runs under QEMU's Arduino Uno machine) ----
    const avr = b.resolveTargetQuery(.{
        .cpu_arch = .avr,
        .cpu_model = .{ .explicit = &std.Target.avr.cpu.atmega328p },
        .os_tag = .freestanding,
        .abi = .none,
    });
    const avr_mod = b.createModule(.{
        .root_source_file = b.path("src/fw_avr.zig"),
        .target = avr,
        .optimize = .ReleaseSmall,
        .single_threaded = true,
        .strip = false,
    });
    const avr_exe = b.addExecutable(.{ .name = "fw-avr.elf", .root_module = avr_mod });
    // Zig 0.17.1's bundled compiler_rt does not compile for AVR (flash address space): this firmware needs none of it.
    avr_exe.bundle_compiler_rt = false;
    avr_exe.setLinkerScript(b.path("avr.ld"));
    b.installArtifact(avr_exe);

    // ---- one program, four processors (see section 20.7) ----
    const rv32 = b.resolveTargetQuery(.{
        .cpu_arch = .riscv32,
        .os_tag = .freestanding,
        .abi = .none,
        .cpu_features_sub = std.Target.riscv.featureSet(&.{ .f, .d }),
    });
    const thumb = b.resolveTargetQuery(.{
        .cpu_arch = .thumb,
        .cpu_model = .{ .explicit = &std.Target.arm.cpu.cortex_m3 },
        .os_tag = .freestanding,
        .abi = .eabi,
    });
    const portable = .{
        .{ "riscv64", rv64, "rv.ld", false },
        .{ "riscv32", rv32, "rv.ld", false },
        .{ "thumb", thumb, "thumb.ld", false },
        .{ "avr", avr, "avr.ld", true },
    };
    inline for (portable) |p| {
        const opts = b.addOptions();
        opts.addOption(bool, "clear_bss", true);
        opts.addOption(bool, "dirty_ram", false);
        const mod = b.createModule(.{
            .root_source_file = b.path("src/portable.zig"),
            .target = p[1],
            .optimize = .ReleaseSmall,
            .single_threaded = true,
            .strip = false,
            .code_model = if (p[0].len >= 5 and p[0][0] == 'r') .medium else .default,
        });
        mod.addOptions("config", opts);
        const exe = b.addExecutable(.{ .name = "hello-" ++ p[0] ++ ".elf", .root_module = mod });
        if (p[3]) exe.bundle_compiler_rt = false;
        if (comptime std.mem.eql(u8, p[0], "thumb")) exe.entry = .{ .symbol_name = "reset" };
        exe.setLinkerScript(b.path(p[2]));
        b.installArtifact(exe);
    }

    // ---- unit tests of the bus drivers, on this machine ----
    const host = b.standardTargetOptions(.{});
    const bus_test = b.createModule(.{ .root_source_file = b.path("src/bus_test.zig"), .target = host, .optimize = .Debug });
    const run_tests = b.addRunArtifact(b.addTest(.{ .root_module = bus_test }));
    b.step("test", "Run the unit tests of the bus drivers").dependOn(&run_tests.step);
}
