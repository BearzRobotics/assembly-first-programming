const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const test_step = b.step("test", "Run the unit tests");

    // Chapter 15's system-call layer and configuration parser, imported by path (one copy of each in the book).
    const sys = b.createModule(.{ .root_source_file = b.path("../15-services-and-process-supervision/src/sys.zig"), .target = target, .optimize = optimize });
    const config = b.createModule(.{ .root_source_file = b.path("../15-services-and-process-supervision/src/config.zig"), .target = target, .optimize = optimize });

    // `minisup` is the reference. `minisup-nomask` is the same program with the one line of the signal-mask reset left out:
    // the control that the acceptance suite must reject (the services would never see SIGTERM).
    inline for (.{ .{ "minisup", false }, .{ "minisup-nomask", true } }) |v| {
        const m = b.createModule(.{ .root_source_file = b.path("src/minisup.zig"), .target = target, .optimize = optimize });
        m.addImport("sys", sys);
        m.addImport("config", config);
        const opts = b.addOptions();
        opts.addOption(bool, "keep_signal_mask", v[1]);
        m.addImport("bugs", opts.createModule());
        b.installArtifact(b.addExecutable(.{ .name = v[0], .root_module = m }));
        if (!v[1]) test_step.dependOn(&b.addRunArtifact(b.addTest(.{ .root_module = m })).step);
    }
}
