//! The back end of zc: IR -> x86-64 assembly text for llvm-mc (Intel syntax). Zig 0.17.1.
//! Every value lives on the machine stack between instructions: simple, slow, easy to check.
const std = @import("std");
const Allocator = std.mem.Allocator;
const ir = @import("ir.zig");
const build_options = @import("config");

const arg_regs = [_][]const u8{ "rdi", "rsi", "rdx", "rcx", "r8", "r9" };

fn symbol(name: []const u8, buf: []u8) []const u8 {
    if (std.mem.eql(u8, name, "main")) return "zc_main";
    return std.fmt.bufPrint(buf, "f_{s}", .{name}) catch unreachable;
}

fn emitFunc(f: ir.Function, out: *std.ArrayList(u8), gpa: Allocator) !void {
    var buf: [128]u8 = undefined;
    const sym = symbol(f.name, &buf);
    try out.print(gpa, "    .globl {s}\n{s}:\n    push rbp\n    mov rbp, rsp\n", .{ sym, sym });
    if (f.nslots > 0) try out.print(gpa, "    sub rsp, {d}\n", .{f.nslots * 8});
    for (0..f.nparams) |i| try out.print(gpa, "    mov [rbp-{d}], {s}\n", .{ (i + 1) * 8, arg_regs[i] });
    for (f.code) |ins| switch (ins) {
        .push => |v| if (v >= std.math.minInt(i32) and v <= std.math.maxInt(i32))
            try out.print(gpa, "    push {d}\n", .{v})
        else
            try out.print(gpa, "    movabs rax, {d}\n    push rax\n", .{v}),
        .load => |n| try out.print(gpa, "    push qword ptr [rbp-{d}]\n", .{(n + 1) * 8}),
        .store => |n| try out.print(gpa, "    pop qword ptr [rbp-{d}]\n", .{(n + 1) * 8}),
        .bin => |op| {
            try out.appendSlice(gpa, "    pop rcx\n    pop rax\n");
            switch (op) {
                .add => try out.appendSlice(gpa, "    add rax, rcx\n"),
                // build option `bug_swap_sub`: the deliberately wrong compiler of the chapter's control experiment
                .sub => try out.appendSlice(gpa, if (build_options.bug_swap_sub) "    sub rcx, rax\n    mov rax, rcx\n" else "    sub rax, rcx\n"),
                .mul => try out.appendSlice(gpa, "    imul rax, rcx\n"),
                .div => try out.appendSlice(gpa, "    cqo\n    idiv rcx\n"),
                .mod => try out.appendSlice(gpa, "    cqo\n    idiv rcx\n    mov rax, rdx\n"),
                .lt, .le, .gt, .ge, .eq, .ne => {
                    const cc = switch (op) {
                        .lt => "l", .le => "le", .gt => "g", .ge => "ge", .eq => "e", .ne => "ne",
                        else => unreachable,
                    };
                    try out.print(gpa, "    cmp rax, rcx\n    set{s} al\n    movzx eax, al\n", .{cc});
                },
            }
            try out.appendSlice(gpa, "    push rax\n");
        },
        .neg => try out.appendSlice(gpa, "    neg qword ptr [rsp]\n"),
        .not => try out.appendSlice(gpa, "    pop rax\n    test rax, rax\n    sete al\n    movzx eax, al\n    push rax\n"),
        .call => |c| {
            var i: usize = c.argc;
            while (i > 0) {
                i -= 1;
                try out.print(gpa, "    pop {s}\n", .{arg_regs[i]});
            }
            var nb: [128]u8 = undefined;
            try out.print(gpa, "    call {s}\n    push rax\n", .{symbol(c.name, &nb)});
        },
        .drop => try out.appendSlice(gpa, "    add rsp, 8\n"),
        // the runtime is Zig code that expects an aligned stack: align it for this one call (r12 is callee-saved)
        .print => try out.appendSlice(gpa, "    pop rdi\n    mov r12, rsp\n    and rsp, -16\n    call zc_print\n    mov rsp, r12\n"),
        .ret => try out.appendSlice(gpa, "    pop rax\n    leave\n    ret\n"),
        .label => |n| try out.print(gpa, ".L{s}_{d}:\n", .{ f.name, n }),
        .jmp => |n| try out.print(gpa, "    jmp .L{s}_{d}\n", .{ f.name, n }),
        .jz => |n| try out.print(gpa, "    pop rax\n    test rax, rax\n    jz .L{s}_{d}\n", .{ f.name, n }),
        .jnz => |n| try out.print(gpa, "    pop rax\n    test rax, rax\n    jnz .L{s}_{d}\n", .{ f.name, n }),
    };
}

pub fn emit(m: ir.Module, out: *std.ArrayList(u8), gpa: Allocator) !void {
    try out.appendSlice(gpa, "    .intel_syntax noprefix\n    .text\n");
    for (m.funcs) |f| try emitFunc(f, out, gpa);
    try emitFunc(m.main, out, gpa);
    try out.appendSlice(gpa, "    .section .note.GNU-stack,\"\",@progbits\n");
}
