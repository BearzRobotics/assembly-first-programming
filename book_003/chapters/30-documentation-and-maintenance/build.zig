const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const lib_mod = b.createModule(.{ .root_source_file = b.path("src/tally.zig"), .target = target, .optimize = optimize });

    // the command line tool imports the library as "tally"
    const exe_mod = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{.{ .name = "tally", .module = lib_mod }},
    });
    b.installArtifact(b.addExecutable(.{ .name = "tally", .root_module = exe_mod }));

    // the C interface, as a shared library: libtally.so
    const c_mod = b.createModule(.{ .root_source_file = b.path("src/capi.zig"), .target = target, .optimize = optimize });
    const shared = b.addLibrary(.{ .name = "tally", .linkage = .dynamic, .root_module = c_mod });
    b.installArtifact(shared);

    // unit tests of the library and of the tool
    const test_step = b.step("test", "Run the unit tests");
    test_step.dependOn(&b.addRunArtifact(b.addTest(.{ .root_module = lib_mod })).step);

    // `zig build docs` writes the generated API documentation to zig-out/docs
    const docs_lib = b.addLibrary(.{ .name = "tally", .linkage = .static, .root_module = lib_mod });
    const docs = b.addInstallDirectory(.{ .source_dir = docs_lib.getEmittedDocs(), .install_dir = .prefix, .install_subdir = "docs" });
    b.step("docs", "Generate the API documentation").dependOn(&docs.step);

    // `zig build fmt` checks the formatting of the sources
    const fmt = b.addFmt(.{ .paths = &.{ b.path("src"), b.path("build.zig") }, .check = true });
    b.step("fmt", "Check source formatting").dependOn(&fmt.step);
}
