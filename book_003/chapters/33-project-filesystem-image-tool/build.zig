const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const test_step = b.step("test", "Run the unit tests");

    // Chapter 10's system-call layer and Chapter 11's sector device and partition-table code, imported by path.
    const sys = b.createModule(.{ .root_source_file = b.path("../10-files-and-filesystems/src/sys.zig"), .target = target, .optimize = optimize });
    const blk = b.createModule(.{ .root_source_file = b.path("../11-storage-and-block-devices/src/blk.zig"), .target = target, .optimize = optimize });
    blk.addImport("sys", sys);
    const part = b.createModule(.{ .root_source_file = b.path("../11-storage-and-block-devices/src/part.zig"), .target = target, .optimize = optimize });
    part.addImport("blk", blk);

    // `imgtool` is the reference. The other two are the same program with one classic mistake put back, the controls that the
    // acceptance suite must reject: files read as if their clusters were consecutive; deleted entries listed.
    inline for (.{ .{ "imgtool", false, false }, .{ "imgtool-contiguous", true, false }, .{ "imgtool-deleted", false, true } }) |v| {
        const m = b.createModule(.{ .root_source_file = b.path("src/imgtool.zig"), .target = target, .optimize = optimize });
        m.addImport("sys", sys);
        m.addImport("blk", blk);
        m.addImport("part", part);
        const opts = b.addOptions();
        opts.addOption(bool, "contiguous", v[1]);
        opts.addOption(bool, "show_deleted", v[2]);
        m.addImport("bugs", opts.createModule());
        b.installArtifact(b.addExecutable(.{ .name = v[0], .root_module = m }));
        if (!v[1] and !v[2]) test_step.dependOn(&b.addRunArtifact(b.addTest(.{ .root_module = m })).step);
    }
}
