const std = @import("std");

// The solutions are small programs that import the chapter's modules by path. `zig build` here builds all of them.
pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const sys = b.createModule(.{ .root_source_file = b.path("../../../chapters/10-files-and-filesystems/src/sys.zig"), .target = target, .optimize = optimize });
    const fsutil = b.createModule(.{ .root_source_file = b.path("../../../chapters/10-files-and-filesystems/src/fsutil.zig"), .target = target, .optimize = optimize });
    fsutil.addImport("sys", sys);
    const tfs = b.createModule(.{ .root_source_file = b.path("../../../chapters/10-files-and-filesystems/src/tfs.zig"), .target = target, .optimize = optimize });
    tfs.addImport("sys", sys);
    for ([_][]const u8{ "ex1_overwrite", "ex2_zstat", "ex3_zdu", "challenge_cp" }) |name| {
        const m = b.createModule(.{ .root_source_file = b.path(b.fmt("{s}.zig", .{name})), .target = target, .optimize = optimize });
        m.addImport("sys", sys);
        m.addImport("fsutil", fsutil);
        m.addImport("tfs", tfs);
        b.installArtifact(b.addExecutable(.{ .name = name, .root_module = m }));
    }
}
