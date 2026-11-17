const std = @import("std");

// The solutions that run as x86 guests under QEMU (built like the chapter's guests) and the ones that run on the host.
pub fn build(b: *std.Build) void {
    const guest_target = b.resolveTargetQuery(.{
        .cpu_arch = .x86,
        .os_tag = .freestanding,
        .abi = .none,
        .cpu_features_sub = std.Target.x86.featureSet(&.{ .mmx, .sse, .sse2, .avx, .avx2 }),
        .cpu_features_add = std.Target.x86.featureSet(&.{.soft_float}),
    });
    const chapter = "../../../chapters/19-communicating-with-hardware/";
    const lib = b.createModule(.{
        .root_source_file = b.path(chapter ++ "src/lib.zig"),
        .target = guest_target,
        .optimize = .ReleaseSmall,
        .single_threaded = true,
    });
    inline for (.{ "ex3_fwcfg", "ex5_dmalimit" }) |name| {
        const mod = b.createModule(.{
            .root_source_file = b.path(name ++ ".zig"),
            .target = guest_target,
            .optimize = .ReleaseSmall,
            .single_threaded = true,
            .imports = &.{.{ .name = "ch19", .module = lib }},
        });
        const exe = b.addExecutable(.{ .name = name ++ ".elf", .root_module = mod });
        exe.setLinkerScript(b.path(chapter ++ "link.ld"));
        b.installArtifact(exe);
    }
    // ex4 and ex6 run on the host.
    const host = b.standardTargetOptions(.{});
    const t4 = b.createModule(.{ .root_source_file = b.path("ex4_bar_test.zig"), .target = host, .optimize = .Debug, .imports = &.{.{
        .name = "pcidecode",
        .module = b.createModule(.{ .root_source_file = b.path(chapter ++ "src/pcidecode.zig"), .target = host }),
    }} });
    const run4 = b.addRunArtifact(b.addTest(.{ .root_module = t4 }));
    b.step("test", "Run the host-side solutions").dependOn(&run4.step);
}
