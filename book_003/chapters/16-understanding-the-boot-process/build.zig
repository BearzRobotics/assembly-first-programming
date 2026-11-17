const std = @import("std");

pub fn build(b: *std.Build) void {
    const host = b.standardTargetOptions(.{});

    const diskinfo = b.addExecutable(.{
        .name = "diskinfo",
        .root_module = b.createModule(.{ .root_source_file = b.path("src/diskinfo.zig"), .target = host, .optimize = .ReleaseSafe }),
    });
    b.installArtifact(diskinfo);

    // /init: a static Linux program (musl-free: no libc at all), whatever the host is
    const linux_target = b.resolveTargetQuery(.{ .cpu_arch = .x86_64, .os_tag = .linux, .abi = .none });
    const init = b.addExecutable(.{
        .name = "init",
        .root_module = b.createModule(.{ .root_source_file = b.path("src/init.zig"), .target = linux_target, .optimize = .ReleaseSmall, .strip = true }),
    });
    b.installArtifact(init);

    // a UEFI application: UEFI is its own target (x86_64-uefi), the output is a PE32+ file
    const uefi_target = b.resolveTargetQuery(.{ .cpu_arch = .x86_64, .os_tag = .uefi, .abi = .msvc });
    const efi = b.addExecutable(.{
        .name = "bootx64",
        .root_module = b.createModule(.{ .root_source_file = b.path("src/efi_hello.zig"), .target = uefi_target, .optimize = .ReleaseSmall }),
    });
    b.installArtifact(efi);

    const t = b.addTest(.{ .root_module = b.createModule(.{ .root_source_file = b.path("src/parts.zig"), .target = host }) });
    b.step("test", "Run the unit tests").dependOn(&b.addRunArtifact(t).step);
}
