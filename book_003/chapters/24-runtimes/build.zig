const std = @import("std");

pub fn build(b: *std.Build) void {
    const host = b.standardTargetOptions(.{});
    const optimize = b.option(std.builtin.Optimize, "optimize", "optimization mode (default: safe: the safety checks stay)") orelse .safe;
    // programs that run on our own runtime: static, no libc, fixed address
    const rt_target = b.resolveTargetQuery(.{ .cpu_arch = .x86_64, .os_tag = .linux, .abi = .none });
    const freelist = b.createModule(.{ .root_source_file = b.path("../07-memory-allocators/src/freelist.zig"), .target = rt_target, .optimize = optimize });
    const rt = b.createModule(.{ .root_source_file = b.path("src/rt.zig"), .target = rt_target, .optimize = optimize });
    rt.addImport("freelist", freelist);

    const vm_rt = b.createModule(.{ .root_source_file = b.path("src/vm.zig"), .target = rt_target, .optimize = optimize });
    const green = b.createModule(.{ .root_source_file = b.path("src/green.zig"), .target = rt_target, .optimize = optimize });
    inline for (.{ "hello_rt", "min_rt", "rt_panic", "green_demo", "mu_rt" }) |name| {
        const m = b.createModule(.{ .root_source_file = b.path("src/" ++ name ++ ".zig"), .target = rt_target, .optimize = optimize, .strip = false });
        m.addImport("rt", rt);
        m.addImport("green", green);
        m.addImport("vm", vm_rt);
        const exe = b.addExecutable(.{ .name = name, .root_module = m });
        exe.image_base = 0x400000;
        exe.pie = false;
        b.installArtifact(exe);
    }
    // the same program twice: with and without the runtime's TLS set-up (section 24.4)
    inline for (.{ true, false }) |with_tls| {
        const opts = b.addOptions();
        opts.addOption(bool, "tls", with_tls);
        const m = b.createModule(.{ .root_source_file = b.path("src/rt_tls.zig"), .target = rt_target, .optimize = optimize, .strip = false });
        m.addImport("rt", rt);
        m.addOptions("config", opts);
        const exe = b.addExecutable(.{ .name = if (with_tls) "rt_tls" else "rt_tls_off", .root_module = m });
        exe.image_base = 0x400000;
        exe.pie = false;
        b.installArtifact(exe);
    }
    // the same virtual machine on Zig's own runtime (standard start-up code, C-library-free but with std's main)
    const vm_host = b.createModule(.{ .root_source_file = b.path("src/vm.zig"), .target = host, .optimize = optimize });
    const mu_mod = b.createModule(.{ .root_source_file = b.path("src/mu.zig"), .target = host, .optimize = optimize });
    mu_mod.addImport("vm", vm_host);
    b.installArtifact(b.addExecutable(.{ .name = "mu", .root_module = mu_mod }));

    // the same one-line program on Zig's standard start-up code, without and with the C library (section 24.2)
    inline for (.{ false, true }) |libc| {
        const m = b.createModule(.{ .root_source_file = b.path("src/hello_std.zig"), .target = host, .optimize = optimize, .link_libc = libc });
        b.installArtifact(b.addExecutable(.{ .name = if (libc) "hello_zig_libc" else "hello_zig", .root_module = m }));
    }

    b.installArtifact(b.addExecutable(.{ .name = "panic_std", .root_module = b.createModule(.{ .root_source_file = b.path("src/panic_std.zig"), .target = host, .optimize = optimize }) }));

    // the deliberately wrong collectors are selected at run time (--bug NAME); the unit tests of the machine:
    const tests = b.addTest(.{ .root_module = vm_host });
    b.step("test", "Run the unit tests of the virtual machine").dependOn(&b.addRunArtifact(tests).step);
}
