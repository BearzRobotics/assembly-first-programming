const std = @import("std");

pub fn build(b: *std.Build) void {
    const chapter = "../../../chapters/20-embedded-systems/";
    const host = b.standardTargetOptions(.{});
    const host_lib = b.createModule(.{ .root_source_file = b.path(chapter ++ "src/lib.zig"), .target = host });

    // host-side tests: exercises 3 and 5, the challenge
    const test_step = b.step("test", "Run the host-side solutions");
    inline for (.{ "ex3_spi_mode3.zig", "ex5_pool_test.zig", "challenge_thermo.zig" }) |f| {
        const mod = b.createModule(.{ .root_source_file = b.path(f), .target = host, .imports = &.{.{ .name = "ch20", .module = host_lib }} });
        test_step.dependOn(&b.addRunArtifact(b.addTest(.{ .root_module = mod })).step);
    }

    // AVR firmware: exercise 4 and the documentation exercise
    const avr_target = b.resolveTargetQuery(.{
        .cpu_arch = .avr,
        .cpu_model = .{ .explicit = &std.Target.avr.cpu.atmega328p },
        .os_tag = .freestanding,
        .abi = .none,
    });
    const avr_lib = b.createModule(.{
        .root_source_file = b.path(chapter ++ "src/lib.zig"),
        .target = avr_target,
        .optimize = .ReleaseSmall,
        .single_threaded = true,
    });
    inline for (.{ "ex4_blink", "doc_baud_103", "doc_baud_51" }) |name| {
        const src = if (comptime std.mem.startsWith(u8, name, "doc_baud")) "doc_baud" else name;
        const opts = b.addOptions();
        opts.addOption(u16, "ubrr", if (comptime std.mem.endsWith(u8, name, "_51")) 51 else 103);
        const mod = b.createModule(.{
            .root_source_file = b.path(src ++ ".zig"),
            .target = avr_target,
            .optimize = .ReleaseSmall,
            .single_threaded = true,
            .strip = false,
            .imports = &.{.{ .name = "ch20", .module = avr_lib }},
        });
        mod.addOptions("cfg", opts);
        const exe = b.addExecutable(.{ .name = name ++ ".elf", .root_module = mod });
        exe.bundle_compiler_rt = false;
        exe.setLinkerScript(b.path(chapter ++ "avr.ld"));
        b.installArtifact(exe);
    }
}
