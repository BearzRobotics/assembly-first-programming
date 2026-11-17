const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // sys.zig is a module of its own so that every program (and later chapters) imports it by name
    const sys = b.createModule(.{ .root_source_file = b.path("src/sys.zig"), .target = target, .optimize = optimize });

    const test_step = b.step("test", "Run the unit tests");
    const sys_tests = b.addTest(.{ .root_module = sys });
    test_step.dependOn(&b.addRunArtifact(sys_tests).step);

    for ([_][]const u8{ "sysnum", "forkdemo", "fds", "memprot", "perms", "envdump", "procinfo" }) |name| {
        const mod = b.createModule(.{
            .root_source_file = b.path(b.fmt("src/{s}.zig", .{name})),
            .target = target,
            .optimize = optimize,
        });
        mod.addImport("sys", sys);
        b.installArtifact(b.addExecutable(.{ .name = name, .root_module = mod }));
    }
}
