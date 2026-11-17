//! ioprobe: what may an ordinary process do to reach hardware? Each attempt is made and its outcome printed.
const std = @import("std");
const linux = std.os.linux;

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    var out_buf: [2048]u8 = undefined;
    var w = std.Io.File.stdout().writer(io, &out_buf);
    const out = &w.interface;

    try out.print("uid {d}\n", .{linux.getuid()});

    // 1. ioperm(0x3f8, 8, 1): ask the kernel for access to the serial port's I/O ports.
    const r1 = linux.syscall3(.ioperm, 0x3f8, 8, 1);
    try out.print("ioperm(0x3f8, 8, 1): {s}\n", .{errName(r1)});

    // 2. iopl(3): ask for access to all I/O ports.
    const r2 = linux.syscall1(.iopl, 3);
    try out.print("iopl(3): {s}\n", .{errName(r2)});

    // 3. /dev/mem and /dev/port: raw physical memory and raw I/O ports.
    inline for (.{ "/dev/mem", "/dev/port" }) |path| {
        const r = linux.open(path, .{ .ACCMODE = .RDONLY }, 0);
        try out.print("open({s}, O_RDONLY): {s}\n", .{ path, errName(r) });
        if (linux.errno(r) == .SUCCESS) _ = linux.close(@intCast(r));
    }

    // 4. The PCI configuration space of device 00:00.0 through sysfs: the first 64 bytes may be read by anyone.
    const fd = linux.open("/sys/bus/pci/devices/0000:00:00.0/config", .{ .ACCMODE = .RDONLY }, 0);
    if (linux.errno(fd) != .SUCCESS) {
        try out.print("sysfs config of 0000:00:00.0: {s}\n", .{errName(fd)});
    } else {
        var buf: [256]u8 = undefined;
        const n = linux.read(@intCast(fd), &buf, buf.len);
        try out.print("sysfs config of 0000:00:00.0: read {d} bytes of 256 requested\n", .{n});
        _ = linux.close(@intCast(fd));
    }
    try out.flush();
}

fn errName(r: usize) []const u8 {
    return switch (linux.errno(r)) {
        .SUCCESS => "success",
        .PERM => "EPERM (operation not permitted)",
        .ACCES => "EACCES (permission denied)",
        .NOENT => "ENOENT (no such file)",
        .NOSYS => "ENOSYS (not implemented)",
        else => "another error",
    };
}
