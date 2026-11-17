const std = @import("std");

// The solution programs reuse the chapter's modules (../../../chapters/14-interprocess-communication/src).
const programs = [_][]const u8{ "ex1_pipesz", "ex3_send", "ex3_recv", "ex4_mqfull", "ex5_selfpipe", "ring", "doc_atomic" };

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const fdpass = b.createModule(.{
        .root_source_file = b.path("../../../chapters/14-interprocess-communication/src/fdpass.zig"),
        .target = target,
        .optimize = optimize,
    });
    for (programs) |name| {
        const mod = b.createModule(.{
            .root_source_file = b.path(b.fmt("{s}.zig", .{name})),
            .target = target,
            .optimize = if (std.mem.eql(u8, name, "ring")) .ReleaseSafe else optimize,
        });
        mod.addImport("fdpass", fdpass);
        b.installArtifact(b.addExecutable(.{ .name = name, .root_module = mod }));
    }
}
