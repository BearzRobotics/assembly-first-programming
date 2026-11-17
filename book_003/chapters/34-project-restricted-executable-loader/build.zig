const std = @import("std");

pub const Fault = enum { none, skip_reloc, allow_wx, no_seccomp, no_rlimit, wrong_exit, keep_handlers };

pub fn build(b: *std.Build) void {
    const host = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const guest_target = b.resolveTargetQuery(.{ .cpu_arch = .x86_64, .os_tag = .linux, .abi = .none });

    // the reference loader, and the loaders with one deliberate fault each (the controls of the acceptance test)
    inline for (.{ .none, .skip_reloc, .allow_wx, .no_seccomp, .no_rlimit, .wrong_exit, .keep_handlers }) |fault| {
        const options = b.addOptions();
        options.addOption(Fault, "fault", fault);
        const mod = b.createModule(.{ .root_source_file = b.path("src/main.zig"), .target = host, .optimize = optimize });
        mod.addOptions("config", options);
        const exe = b.addExecutable(.{ .name = if (fault == .none) "rload" else "rload-" ++ @tagName(fault), .root_module = mod });
        b.installArtifact(exe);
    }

    // the guests: freestanding, static.  The first group at fixed addresses (ET_EXEC), the second position-independent (ET_DYN).
    inline for (.{ "hello", "args", "exit7", "bss", "spin", "hog", "forbidden", "badwrite", "tlsuse", "crash" }) |name| {
        const g = b.addExecutable(.{ .name = name, .root_module = b.createModule(.{
            .root_source_file = b.path("src/guests/" ++ name ++ ".zig"),
            .target = guest_target,
            .optimize = .ReleaseSmall,
            .strip = false,
        }) });
        g.image_base = 0x400000;
        g.pie = false;
        b.installArtifact(g);
    }
    inline for (.{ "pie_rel", "hello", "relro" }) |name| {
        const g = b.addExecutable(.{ .name = name ++ "_pie", .root_module = b.createModule(.{
            .root_source_file = b.path("src/guests/" ++ name ++ ".zig"),
            .target = guest_target,
            .optimize = .ReleaseSmall,
            .strip = false,
        }) });
        g.pie = true;
        b.installArtifact(g);
    }

    const tests = b.addTest(.{ .root_module = b.createModule(.{ .root_source_file = b.path("src/elf.zig"), .target = host, .optimize = .Debug }) });
    const bpf_tests = b.addTest(.{ .root_module = b.createModule(.{ .root_source_file = b.path("src/policy.zig"), .target = host, .optimize = .Debug }) });
    const step = b.step("test", "Run the unit tests");
    step.dependOn(&b.addRunArtifact(tests).step);
    step.dependOn(&b.addRunArtifact(bpf_tests).step);
}
