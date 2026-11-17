const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const sys = b.createModule(.{ .root_source_file = b.path("../../../chapters/10-files-and-filesystems/src/sys.zig"), .target = target, .optimize = optimize });
    const blk = b.createModule(.{ .root_source_file = b.path("../../../chapters/11-storage-and-block-devices/src/blk.zig"), .target = target, .optimize = optimize });
    blk.addImport("sys", sys);
    const part = b.createModule(.{ .root_source_file = b.path("../../../chapters/11-storage-and-block-devices/src/part.zig"), .target = target, .optimize = optimize });
    part.addImport("blk", blk);
    for ([_][]const u8{ "ex6_counts", "challenge_fallback" }) |name| {
        const m = b.createModule(.{ .root_source_file = b.path(b.fmt("{s}.zig", .{name})), .target = target, .optimize = optimize });
        m.addImport("sys", sys);
        m.addImport("blk", blk);
        m.addImport("part", part);
        b.installArtifact(b.addExecutable(.{ .name = name, .root_module = m }));
    }
}
