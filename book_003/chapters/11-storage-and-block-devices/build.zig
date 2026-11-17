const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const test_step = b.step("test", "Run the unit tests");

    // The system-call layer is Chapter 10's: one copy, imported by path.
    const sys = b.createModule(.{ .root_source_file = b.path("../10-files-and-filesystems/src/sys.zig"), .target = target, .optimize = optimize });
    const blk = b.createModule(.{ .root_source_file = b.path("src/blk.zig"), .target = target, .optimize = optimize });
    blk.addImport("sys", sys);
    const part = b.createModule(.{ .root_source_file = b.path("src/part.zig"), .target = target, .optimize = optimize });
    part.addImport("blk", blk);

    const programs = [_]struct { name: []const u8, file: []const u8 }{
        .{ .name = "disktool", .file = "src/disktool.zig" },
        .{ .name = "directio", .file = "src/directio.zig" },
        .{ .name = "uring", .file = "src/uring.zig" },
    };
    for (programs) |p| {
        const m = b.createModule(.{ .root_source_file = b.path(p.file), .target = target, .optimize = optimize });
        m.addImport("sys", sys);
        m.addImport("blk", blk);
        m.addImport("part", part);
        b.installArtifact(b.addExecutable(.{ .name = p.name, .root_module = m }));
    }
    test_step.dependOn(&b.addRunArtifact(b.addTest(.{ .root_module = part })).step);
}
