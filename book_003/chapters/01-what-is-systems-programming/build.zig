const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // name, source, whether libc is linked
    const programs = [_]struct { []const u8, []const u8, bool }{
        .{ "hello_std", "src/hello_std.zig", false },
        .{ "hello_libc", "src/hello_libc.zig", true },
        .{ "hello_raw", "src/hello_raw.zig", false },
        .{ "hello_asm", "src/hello_asm.zig", false },
        .{ "bytes", "src/bytes.zig", false },
        .{ "fdleak", "src/fdleak.zig", false },
        .{ "errshape", "src/errshape.zig", true },
    };
    const test_step = b.step("test", "Run the unit tests");
    for (programs) |p| {
        // hello_asm is x86-64 assembly: skip it when the target is another architecture
        if (std.mem.eql(u8, p[0], "hello_asm") and target.result.cpu.arch != .x86_64) continue;
        const mod = b.createModule(.{
            .root_source_file = b.path(p[1]),
            .target = target,
            .optimize = optimize,
            .link_libc = p[2],
        });
        const exe = b.addExecutable(.{ .name = p[0], .root_module = mod });
        b.installArtifact(exe);
        const t = b.addTest(.{ .root_module = mod });
        test_step.dependOn(&b.addRunArtifact(t).step);
    }
}
