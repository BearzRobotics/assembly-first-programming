const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const test_step = b.step("test", "Run the unit tests");
    const sys = b.createModule(.{ .root_source_file = b.path("../../../chapters/10-files-and-filesystems/src/sys.zig"), .target = target, .optimize = optimize });
    const cli = b.createModule(.{ .root_source_file = b.path("../../../chapters/31-project-unix-utility-suite/src/cli.zig"), .target = target, .optimize = optimize });
    cli.addImport("sys", sys);
    const m = b.createModule(.{ .root_source_file = b.path("src/zuniq.zig"), .target = target, .optimize = optimize });
    m.addImport("sys", sys);
    m.addImport("cli", cli);
    b.installArtifact(b.addExecutable(.{ .name = "zuniq", .root_module = m }));
    test_step.dependOn(&b.addRunArtifact(b.addTest(.{ .root_module = m })).step);
}
