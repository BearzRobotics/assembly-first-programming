const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});

    // perflab is always built with optimisation: a benchmark of a Debug build measures the Debug checks.
    // perflab_debug is the same program in Debug, built to show exactly that.
    inline for (.{ .{ "perflab", std.builtin.OptimizeMode.ReleaseFast }, .{ "perflab_debug", std.builtin.OptimizeMode.Debug } }) |spec| {
        const exe = b.addExecutable(.{
            .name = spec[0],
            .root_module = b.createModule(.{
                .root_source_file = b.path("src/main.zig"),
                .target = target,
                .optimize = spec[1],
            }),
        });
        b.installArtifact(exe);
    }

    const tests = b.addTest(.{ .root_module = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = .Debug,
    }) });
    b.step("test", "Run the unit tests").dependOn(&b.addRunArtifact(tests).step);
}
