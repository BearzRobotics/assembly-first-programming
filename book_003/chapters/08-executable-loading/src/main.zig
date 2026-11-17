//! eload: a restricted educational loader.
//!   eload PROGRAM [ARGS...]       load PROGRAM into this process and run it
//!   eload --plan PROGRAM          say what would be mapped and passed; run nothing
//!   eload --drop N PROGRAM ...    leave auxiliary-vector entry N out (exercise 4)
//! Accepted: x86-64 ELF executables with fixed addresses (ET_EXEC) that need no interpreter, position-independent ones (ET_DYN),
//! and dynamically linked programs, whose interpreter (ld.so) is loaded too, exactly as the kernel does.
const std = @import("std");
const linux = std.os.linux;
const elf = @import("elf64.zig");
const loader = @import("loader.zig");

pub fn main(init: std.process.Init) !void {
    var buf: [4096]u8 = undefined;
    var fw = std.Io.File.stdout().writer(init.io, &buf);
    const w = &fw.interface;
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    var i: usize = 1;
    var plan_only = false;
    var drop: ?usize = null;
    while (i < args.len and args[i].len > 1 and args[i][0] == '-') : (i += 1) {
        if (std.mem.eql(u8, args[i], "--plan")) {
            plan_only = true;
        } else if (std.mem.eql(u8, args[i], "--drop") and i + 1 < args.len) {
            i += 1;
            drop = std.fmt.parseInt(usize, args[i], 10) catch return usage(w);
        } else return usage(w);
    }
    if (i >= args.len) return usage(w);
    const path = args[i];
    const guest_args = args[i..];
    if (guest_args.len > 60) return fail(w, path, "too many arguments");
    const env = init.minimal.environ.block.slice;
    if (env.len > 250) return fail(w, path, "too many environment variables");

    const fd = loader.open_ro(path) catch return fail(w, path, "cannot open the file");
    var head: [8192]u8 = undefined;
    const size = loader.file_size(fd);
    const got = linux.pread(fd, &head, @min(size, head.len), 0);
    if (linux.errno(got) != .SUCCESS) return fail(w, path, "cannot read the file");
    const img = elf.parse(head[0..got], size) catch |e| return refuse(w, path, e);

    // an interpreter, if the program asks for one
    var interp_img: ?elf.Image = null;
    var interp_fd: i32 = -1;
    var interp_head: [8192]u8 = undefined;
    var interp_buf: [256:0]u8 = undefined;
    if (img.interp) |name| {
        if (name.len >= interp_buf.len) return fail(w, path, "interpreter path too long");
        @memcpy(interp_buf[0..name.len], name);
        interp_buf[name.len] = 0;
        const ipath: [:0]const u8 = interp_buf[0..name.len :0];
        interp_fd = loader.open_ro(ipath) catch return fail(w, ipath, "cannot open the interpreter");
        const ifsize = loader.file_size(interp_fd);
        const n = linux.pread(interp_fd, &interp_head, @min(ifsize, interp_head.len), 0);
        interp_img = elf.parse(interp_head[0..n], ifsize) catch |e| return refuse(w, ipath, e);
        if (interp_img.?.interp != null) return fail(w, ipath, "the interpreter itself asks for an interpreter");
    }
    const base: u64 = if (img.is_dyn()) loader.main_base else 0;

    if (plan_only) return plan(w, path, &img, if (interp_img) |*x| x else null, base);

    const prog = loader.map_image(fd, &img, base) catch |e| return fail(w, path, @errorName(e));
    var entry = prog.entry;
    var at_base: usize = 0;
    if (interp_img) |*ii| {
        const m = loader.map_image(interp_fd, ii, loader.interp_base) catch |e| return fail(w, path, @errorName(e));
        entry = m.entry;
        at_base = loader.interp_base;
    }
    const aux = [_]loader.Aux{
        .{ .key = loader.AT.PHDR, .value = prog.phdr_addr },
        .{ .key = loader.AT.PHENT, .value = @sizeOf(elf.Phdr) },
        .{ .key = loader.AT.PHNUM, .value = img.ehdr.phnum },
        .{ .key = loader.AT.BASE, .value = at_base },
        .{ .key = loader.AT.FLAGS, .value = 0 },
        .{ .key = loader.AT.ENTRY, .value = prog.entry },
    };
    const sp = loader.build_stack(.{ .argv = guest_args, .envp = @ptrCast(env), .execfn = path, .aux = &aux, .drop = drop, .entry = entry }) catch |e| return fail(w, path, @errorName(e));
    try w.flush();
    // a new program image starts with the files it should see and the signal handlers it expects, not with ours
    _ = linux.close(fd);
    if (interp_fd >= 0) _ = linux.close(interp_fd);
    loader.reset_signals_like_exec();
    loader.jump(sp);
}

fn usage(w: *std.Io.Writer) !void {
    try w.writeAll("usage: eload [--plan] [--drop AT_NUMBER] PROGRAM [ARGS...]\n");
    try w.flush();
    std.process.exit(64);
}

fn refuse(w: *std.Io.Writer, path: []const u8, e: elf.Error) !void {
    try w.print("eload: {s}: refused: {s}\n", .{ path, elf.describe(e) });
    try w.flush();
    std.process.exit(2);
}

fn fail(w: *std.Io.Writer, path: []const u8, what: []const u8) !void {
    try w.print("eload: {s}: {s}\n", .{ path, what });
    try w.flush();
    std.process.exit(3);
}

fn flags_str(f: u32, out: *[3]u8) []const u8 {
    out[0] = if (f & elf.PF_R != 0) 'R' else '-';
    out[1] = if (f & elf.PF_W != 0) 'W' else '-';
    out[2] = if (f & elf.PF_X != 0) 'X' else '-';
    return out;
}

fn plan(w: *std.Io.Writer, path: []const u8, img: *const elf.Image, interp: ?*const elf.Image, base: u64) !void {
    try w.print("file         {s}\n", .{path});
    if (img.is_dyn()) {
        try w.print("type         ET_DYN: positions are relative; this loader puts it at 0x{x}\n", .{base});
    } else try w.writeAll("type         ET_EXEC: fixed addresses\n");
    try w.print("entry        0x{x}\n", .{base + img.ehdr.entry});
    if (img.interp) |n| {
        try w.print("interpreter  {s}, to be loaded at 0x{x}; it will do the dynamic linking\n", .{ n, loader.interp_base });
        if (interp) |ii| try w.print("             (its entry is 0x{x})\n", .{loader.interp_base + ii.ehdr.entry});
    } else try w.writeAll("interpreter  none (statically linked)\n");
    try w.writeAll("segments     PT_LOAD, in file order\n");
    for (img.loads[0..img.nloads], 0..) |l, k| {
        var fb: [3]u8 = undefined;
        try w.print("  {d}  {s}  address 0x{x:0>8}  file offset 0x{x:0>5}  file bytes 0x{x:0>5}  memory bytes 0x{x:0>5}  pages 0x{x}-0x{x}\n", .{
            k, flags_str(l.flags, &fb), base + l.vaddr, l.offset, l.filesz, l.memsz, elf.down(base + l.vaddr), elf.up(base + l.vaddr + l.memsz),
        });
    }
    try w.writeAll("auxiliary vector given to the program: AT_PHDR AT_PHENT AT_PHNUM AT_BASE AT_FLAGS AT_ENTRY (computed here);\n");
    try w.writeAll("  AT_PAGESZ AT_UID AT_EUID AT_GID AT_EGID AT_HWCAP AT_HWCAP2 AT_CLKTCK AT_SECURE AT_SYSINFO_EHDR AT_MINSIGSTKSZ (copied from the kernel's own);\n");
    try w.writeAll("  AT_PLATFORM AT_RANDOM AT_EXECFN (pointing at data built on the new stack)\n");
    try w.flush();
}
