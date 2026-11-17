const std = @import("std");

const programs = [_][]const u8{ "zcat", "zhead", "zwc", "zgrep" };

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const test_step = b.step("test", "Run the unit tests");

    // The system-call layer is Chapter 10's: one copy, imported by path.
    const sys = b.createModule(.{ .root_source_file = b.path("../10-files-and-filesystems/src/sys.zig"), .target = target, .optimize = optimize });
    // The argument parser, the output buffer and the error texts shared by the four utilities.
    const cli = b.createModule(.{ .root_source_file = b.path("src/cli.zig"), .target = target, .optimize = optimize });
    cli.addImport("sys", sys);
    test_step.dependOn(&b.addRunArtifact(b.addTest(.{ .root_module = cli })).step);

    for (programs) |name| {
        const m = b.createModule(.{
            .root_source_file = b.path(b.fmt("src/{s}.zig", .{name})),
            .target = target,
            .optimize = optimize,
        });
        m.addImport("sys", sys);
        m.addImport("cli", cli);
        b.installArtifact(b.addExecutable(.{ .name = name, .root_module = m }));
        test_step.dependOn(&b.addRunArtifact(b.addTest(.{ .root_module = m })).step);
    }
}
