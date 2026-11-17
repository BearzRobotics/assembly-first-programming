const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.option(std.builtin.Optimize, "optimize", "Prioritize performance, safety, or binary size (default: safe)") orelse .safe;
    // the control experiment of the chapter: a compiler with one deliberate mistake (a - b emitted as b - a)
    const bug = b.option(bool, "bug_swap_sub", "build the deliberately wrong compiler") orelse false;
    const opts = b.addOptions();
    opts.addOption(bool, "bug_swap_sub", bug);

    const zc_mod = b.createModule(.{ .root_source_file = b.path("src/zc.zig"), .target = target, .optimize = optimize });
    zc_mod.addOptions("config", opts);
    const zc = b.addExecutable(.{ .name = if (bug) "zc-buggy" else "zc", .root_module = zc_mod });
    b.installArtifact(zc);

    // the runtime is a freestanding object: no libc, `_start` and `zc_print`
    const rt_target = b.resolveTargetQuery(.{ .cpu_arch = .x86_64, .os_tag = .linux, .abi = .none });
    const rt = b.addObject(.{ .name = "rt", .root_module = b.createModule(.{
        .root_source_file = b.path("src/rt.zig"),
        .target = rt_target,
        .optimize = .ReleaseSmall,
        .single_threaded = true,
        .strip = true,
    }) });
    const install_rt = b.addInstallFile(rt.getEmittedBin(), "lib/rt.o");
    b.getInstallStep().dependOn(&install_rt.step);

    const tests = b.addTest(.{ .root_module = zc_mod });
    b.step("test", "Run the unit tests").dependOn(&b.addRunArtifact(tests).step);
}
