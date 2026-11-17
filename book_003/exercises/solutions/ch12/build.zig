const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const sys = b.createModule(.{ .root_source_file = b.path("../../../chapters/10-files-and-filesystems/src/sys.zig"), .target = target, .optimize = optimize });
    const fsutil = b.createModule(.{ .root_source_file = b.path("../../../chapters/10-files-and-filesystems/src/fsutil.zig"), .target = target, .optimize = optimize });
    fsutil.addImport("sys", sys);
    for ([_][]const u8{ "ex2_diskfull", "ex3_ptywin", "ex4_blocksize", "challenge_devwatch" }) |name| {
        const m = b.createModule(.{ .root_source_file = b.path(b.fmt("{s}.zig", .{name})), .target = target, .optimize = optimize });
        m.addImport("sys", sys);
        m.addImport("fsutil", fsutil);
        b.installArtifact(b.addExecutable(.{ .name = name, .root_module = m }));
    }
}
