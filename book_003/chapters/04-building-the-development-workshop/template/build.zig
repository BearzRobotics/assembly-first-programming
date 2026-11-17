const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // 1. the library: a module other projects import, and also compiled as a static library for its documentation
    const lib_mod = b.createModule(.{ .root_source_file = b.path("src/lib.zig"), .target = target, .optimize = optimize });
    const lib = b.addLibrary(.{ .name = "@NAME@_lib", .linkage = .static, .root_module = lib_mod });

    // 2. the executable imports the library by name
    const exe_mod = b.createModule(.{ .root_source_file = b.path("src/main.zig"), .target = target, .optimize = optimize });
    exe_mod.addImport("@NAME@_lib", lib_mod);
    const exe = b.addExecutable(.{ .name = "@NAME@", .root_module = exe_mod });
    b.installArtifact(exe);

    // 3. steps: run, test, docs, fmt
    const run = b.addRunArtifact(exe);
    run.addPassthruArgs();
    b.step("run", "Run the program (arguments after --)").dependOn(&run.step);

    const test_step = b.step("test", "Run the unit tests");
    test_step.dependOn(&b.addRunArtifact(b.addTest(.{ .root_module = lib_mod })).step);
    test_step.dependOn(&b.addRunArtifact(b.addTest(.{ .root_module = exe_mod })).step);

    const docs = b.addInstallDirectory(.{ .source_dir = lib.getEmittedDocs(), .install_dir = .prefix, .install_subdir = "docs" });
    b.step("docs", "Generate API documentation into zig-out/docs").dependOn(&docs.step);

    const fmt = b.addFmt(.{ .paths = &.{ b.path("src"), b.path("build.zig") }, .check = true });
    b.step("fmt", "Check that the source is formatted (zig fmt --check)").dependOn(&fmt.step);
}
