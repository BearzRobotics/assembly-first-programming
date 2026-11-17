const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const test_step = b.step("test", "Run the unit tests");

    // Three small modules shared by the programs: the system-call layer, path/mode helpers, the TFS1 library.
    const sys = b.createModule(.{ .root_source_file = b.path("src/sys.zig"), .target = target, .optimize = optimize });
    const fsutil = b.createModule(.{ .root_source_file = b.path("src/fsutil.zig"), .target = target, .optimize = optimize });
    fsutil.addImport("sys", sys);
    const tfs = b.createModule(.{ .root_source_file = b.path("src/tfs.zig"), .target = target, .optimize = optimize });
    tfs.addImport("sys", sys);

    const programs = [_]struct { name: []const u8, file: []const u8 }{
        .{ .name = "zls", .file = "src/zls.zig" },
        .{ .name = "zwalk", .file = "src/zwalk.zig" },
        .{ .name = "fdtour", .file = "src/fdtour.zig" },
        .{ .name = "mounts", .file = "src/mounts.zig" },
        .{ .name = "tfs", .file = "src/tfs_cli.zig" },
    };
    for (programs) |p| {
        const m = b.createModule(.{ .root_source_file = b.path(p.file), .target = target, .optimize = optimize });
        m.addImport("sys", sys);
        m.addImport("fsutil", fsutil);
        m.addImport("tfs", tfs);
        b.installArtifact(b.addExecutable(.{ .name = p.name, .root_module = m }));
        const t = b.addTest(.{ .root_module = m });
        test_step.dependOn(&b.addRunArtifact(t).step);
    }
    // the library's own tests
    test_step.dependOn(&b.addRunArtifact(b.addTest(.{ .root_module = tfs })).step);
}
