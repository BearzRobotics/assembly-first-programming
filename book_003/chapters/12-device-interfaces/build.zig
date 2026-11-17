const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const test_step = b.step("test", "Run the unit tests");

    // Chapter 10's system-call layer and path helpers: one copy, imported by path.
    const sys = b.createModule(.{ .root_source_file = b.path("../10-files-and-filesystems/src/sys.zig"), .target = target, .optimize = optimize });
    const fsutil = b.createModule(.{ .root_source_file = b.path("../10-files-and-filesystems/src/fsutil.zig"), .target = target, .optimize = optimize });
    fsutil.addImport("sys", sys);

    const programs = [_]struct { name: []const u8, file: []const u8 }{
        .{ .name = "devnode", .file = "src/devnode.zig" },
        .{ .name = "chardev", .file = "src/chardev.zig" },
        .{ .name = "ptydemo", .file = "src/ptydemo.zig" },
        .{ .name = "sysview", .file = "src/sysview.zig" },
        .{ .name = "devperm", .file = "src/devperm.zig" },
    };
    for (programs) |p| {
        const m = b.createModule(.{ .root_source_file = b.path(p.file), .target = target, .optimize = optimize });
        m.addImport("sys", sys);
        m.addImport("fsutil", fsutil);
        b.installArtifact(b.addExecutable(.{ .name = p.name, .root_module = m }));
        test_step.dependOn(&b.addRunArtifact(b.addTest(.{ .root_module = m })).step);
    }
}
