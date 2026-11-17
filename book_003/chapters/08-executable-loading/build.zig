const std = @import("std");

pub fn build(b: *std.Build) void {
    const host = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const guest_target = b.resolveTargetQuery(.{ .cpu_arch = .x86_64, .os_tag = .linux, .abi = .none });

    // the loader: a position-independent executable, so that it sits far from the fixed addresses (0x400000...) of the guests
    const eload = b.addExecutable(.{ .name = "eload", .root_module = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = host,
        .optimize = optimize,
    }) });
    eload.pie = true;
    b.installArtifact(eload);

    // the guests: static, no libc, fixed address 0x400000
    inline for (.{ "hello_raw", "showstack", "zigstd", "perms" }) |name| {
        const g = b.addExecutable(.{ .name = name, .root_module = b.createModule(.{
            .root_source_file = b.path("src/guests/" ++ name ++ ".zig"),
            .target = guest_target,
            .optimize = .ReleaseSmall,
            .strip = false, // keep the symbols: the chapter looks them up with nm
        }) });
        g.image_base = 0x400000;
        g.pie = false;
        b.installArtifact(g);
    }

    const tests = b.addTest(.{ .root_module = b.createModule(.{ .root_source_file = b.path("src/elf64.zig"), .target = host, .optimize = optimize }) });
    b.step("test", "Run the unit tests").dependOn(&b.addRunArtifact(tests).step);
}
