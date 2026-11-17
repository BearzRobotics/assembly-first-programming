const std = @import("std");

// The solution programs reuse the chapter's modules (../../../chapters/13-networking/src).
const programs = [_][]const u8{ "udp_echo", "fill", "relay", "doc_trunc" };

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const net = b.createModule(.{
        .root_source_file = b.path("../../../chapters/13-networking/src/net.zig"),
        .target = target,
        .optimize = optimize,
    });
    for (programs) |name| {
        const mod = b.createModule(.{
            .root_source_file = b.path(b.fmt("{s}.zig", .{name})),
            .target = target,
            .optimize = optimize,
        });
        mod.addImport("net", net);
        b.installArtifact(b.addExecutable(.{ .name = name, .root_module = mod }));
    }
}
