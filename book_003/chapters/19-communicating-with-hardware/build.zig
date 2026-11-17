const std = @import("std");

pub fn build(b: *std.Build) void {
    const optimize = b.standardOptimizeOption(.{});
    const host = b.standardTargetOptions(.{});

    // The guests: 32-bit x86, no operating system, started by QEMU's multiboot loader.
    // The compiler must not use the SSE registers: they are switched off until the code that runs first (ours) switches them on.
    const guest_target = b.resolveTargetQuery(.{
        .cpu_arch = .x86,
        .os_tag = .freestanding,
        .abi = .none,
        .cpu_features_sub = std.Target.x86.featureSet(&.{ .mmx, .sse, .sse2, .avx, .avx2 }),
        .cpu_features_add = std.Target.x86.featureSet(&.{.soft_float}),
    });
    // The same program with Zig's default x86 features: the compiler is then free to use SSE (the control of section 19.3).
    const sse_target = b.resolveTargetQuery(.{ .cpu_arch = .x86, .os_tag = .freestanding, .abi = .none });
    const guests = .{
        .{ "ports", "g_ports", false },
        .{ "pci", "g_pci", false },
        .{ "edu", "g_edu", false },
        .{ "edu_sse", "g_edu", true },
    };
    inline for (guests) |g| {
        const mod = b.createModule(.{
            .root_source_file = b.path("src/" ++ g[1] ++ ".zig"),
            .target = if (g[2]) sse_target else guest_target,
            .optimize = .ReleaseSmall,
            .single_threaded = true,
        });
        const exe = b.addExecutable(.{ .name = g[0] ++ ".elf", .root_module = mod });
        exe.setLinkerScript(b.path("link.ld"));
        b.installArtifact(exe);
    }

    // The host tools: they run on this machine, as an ordinary user.
    inline for (.{ "pcilist", "ioprobe" }) |name| {
        const mod = b.createModule(.{
            .root_source_file = b.path("src/" ++ name ++ ".zig"),
            .target = host,
            .optimize = optimize,
        });
        b.installArtifact(b.addExecutable(.{ .name = name, .root_module = mod }));
    }

    // Unit tests of the pure logic (configuration addresses, BAR decoding), run on the host.
    const test_mod = b.createModule(.{ .root_source_file = b.path("src/pcidecode.zig"), .target = host, .optimize = optimize });
    const run_tests = b.addRunArtifact(b.addTest(.{ .root_module = test_mod }));
    b.step("test", "Run the unit tests").dependOn(&run_tests.step);
}
