const std = @import("std");

pub const Fault = enum { none, no_idt, count_reserved, no_pf_map };

pub fn build(b: *std.Build) void {
    const optimize: std.builtin.OptimizeMode = .ReleaseSmall;
    // 32-bit x86, no operating system, no SSE (it is switched off when the first instruction runs).
    const target = b.resolveTargetQuery(.{
        .cpu_arch = .x86,
        .os_tag = .freestanding,
        .abi = .none,
        .cpu_features_sub = std.Target.x86.featureSet(&.{ .mmx, .sse, .sse2, .avx, .avx2 }),
        .cpu_features_add = std.Target.x86.featureSet(&.{.soft_float}),
    });

    // The reference kernel, and the kernels with one deliberate fault each (the controls of the acceptance tests).
    inline for (.{ .none, .no_idt, .count_reserved, .no_pf_map }) |fault| {
        const options = b.addOptions();
        options.addOption(Fault, "fault", fault);
        const mod = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .single_threaded = true,
            .strip = false, // keep the symbol table: nm and gdb need it
        });
        mod.addOptions("config", options);
        const name = if (fault == .none) "bm.elf" else "bm-" ++ @tagName(fault) ++ ".elf";
        const exe = b.addExecutable(.{ .name = name, .root_module = mod });
        exe.setLinkerScript(b.path("link.ld"));
        b.installArtifact(exe);
    }

    // Unit tests of the pure logic (the multiboot memory-map walk, the page-table index arithmetic): they run on the host.
    const host = b.standardTargetOptions(.{});
    const test_mod = b.createModule(.{ .root_source_file = b.path("src/logic.zig"), .target = host, .optimize = .Debug });
    const run_tests = b.addRunArtifact(b.addTest(.{ .root_module = test_mod }));
    b.step("test", "Run the unit tests").dependOn(&run_tests.step);
}
