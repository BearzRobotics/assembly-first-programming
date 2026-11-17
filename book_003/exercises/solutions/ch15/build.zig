const std = @import("std");

// The solution programs reuse the chapter's sys.zig (../../../chapters/15-services-and-process-supervision/src).
const programs = [_][]const u8{ "ex1_childstat", "ex5_zombie", "doc_pidfd" };

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const sys = b.createModule(.{
        .root_source_file = b.path("../../../chapters/15-services-and-process-supervision/src/sys.zig"),
        .target = target,
        .optimize = optimize,
    });
    for (programs) |name| {
        const mod = b.createModule(.{
            .root_source_file = b.path(b.fmt("{s}.zig", .{name})),
            .target = target,
            .optimize = optimize,
        });
        mod.addImport("sys", sys);
        b.installArtifact(b.addExecutable(.{ .name = name, .root_module = mod }));
    }
}
