const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    // The library, as a dependency: build.zig.zon says where it is (here a path; for a published package a URL and a hash).
    const ztimer = b.dependency("ztimer", .{ .target = target, .optimize = optimize });
    const mod = b.createModule(.{ .root_source_file = b.path("src/main.zig"), .target = target, .optimize = optimize });
    mod.addImport("ztimer", ztimer.module("ztimer"));
    const exe = b.addExecutable(.{ .name = "use_zig", .root_module = mod });
    b.installArtifact(exe);
}
