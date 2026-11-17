//! Interrupts and exceptions.  The processor, on a fault, looks up an 8-byte gate in the interrupt descriptor table, pushes the
//! return state (EFLAGS, CS, EIP, and for some faults an error code) on the current stack and jumps to the gate's handler.
//! Assembly, and why: the entry stubs must save every register and return with IRET, which no compiled function can do.
//! One stub per vector (0-31) pushes the vector number (and a zero where the processor pushed no error code) and jumps to one
//! common routine, which saves the registers and calls the Zig dispatcher.
const std = @import("std");
const hw = @import("hw.zig");
const gdt = @import("gdt.zig");
const paging = @import("paging.zig");
const config = @import("config");

/// What the common stub leaves on the stack, lowest address first (PUSHAD stores EAX first, so EDI is lowest).
pub const Frame = extern struct {
    edi: u32,
    esi: u32,
    ebp: u32,
    esp_saved: u32,
    ebx: u32,
    edx: u32,
    ecx: u32,
    eax: u32,
    vector: u32,
    error_code: u32,
    eip: u32,
    cs: u32,
    eflags: u32,
};

fn has_error_code(v: u32) bool {
    return switch (v) {
        8, 10, 11, 12, 13, 14, 17, 21, 29, 30 => true,
        else => false,
    };
}

comptime {
    // The stubs and the table of their addresses, written out at compile time (GNU assembler syntax).
    @setEvalBranchQuota(10000);
    var text: []const u8 = ".section .text\n";
    var table: []const u8 = ".section .rodata\n.align 4\n.global isr_table\nisr_table:\n";
    for (0..32) |v| {
        const name = std.fmt.comptimePrint("isr{d}", .{v});
        text = text ++ std.fmt.comptimePrint(".global {s}\n{s}:\n", .{ name, name });
        if (!has_error_code(v)) text = text ++ "    pushl $0\n";
        text = text ++ std.fmt.comptimePrint("    pushl ${d}\n    jmp isr_common\n", .{v});
        table = table ++ std.fmt.comptimePrint("    .long {s}\n", .{name});
    }
    text = text ++
        \\isr_common:
        \\    pushal
        \\    pushl %esp
        \\    call dispatch
        \\    addl $4, %esp
        \\    popal
        \\    addl $8, %esp
        \\    iret
        \\
    ;
    asm (text ++ table);
}
extern const isr_table: [32]u32;

const Gate = packed struct(u64) {
    offset_low: u16,
    selector: u16,
    zero: u8 = 0,
    kind: u8, // 0x8E: present, ring 0, 32-bit interrupt gate (interrupts stay off inside the handler)
    offset_high: u16,
};
var idt: [32]Gate align(8) = undefined;
const Ptr = packed struct(u48) { limit: u16, base: u32 };
var ptr: Ptr = undefined;

pub fn load() void {
    for (&idt, 0..) |*g, v| {
        const a = isr_table[v];
        g.* = .{ .offset_low = @truncate(a), .selector = gdt.CODE, .kind = 0x8E, .offset_high = @truncate(a >> 16) };
    }
    ptr = .{ .limit = @sizeOf(@TypeOf(idt)) - 1, .base = @intFromPtr(&idt) };
    asm volatile ("lidt (%[p])"
        :
        : [p] "r" (&ptr),
        : .{ .memory = true });
}

const names = [_][]const u8{
    "divide error",          "debug",             "NMI",                "breakpoint",       "overflow",
    "bound range exceeded",  "invalid opcode",    "device not available", "double fault",    "coprocessor overrun",
    "invalid TSS",           "segment not present", "stack fault",      "general protection", "page fault",
};

/// How many exceptions have been handled; the test kernel's main reads it.
pub var handled: u32 = 0;

export fn dispatch(f: *Frame) callconv(.c) void {
    handled += 1;
    switch (f.vector) {
        0 => {
            hw.print("bm: exception 0 (divide error) eip=0x{x:0>8}\n", .{f.eip});
            // A divide error is a FAULT: the saved EIP is the faulting instruction itself, so returning would divide again.
            // The kernel's own code is `div %ecx`, encoded F7 F1 (two bytes): step over exactly that, and check it is that.
            const code: [*]const u8 = @ptrFromInt(f.eip);
            if (code[0] != 0xF7 or code[1] != 0xF1) {
                hw.puts("bm: the faulting instruction is not the expected div %ecx: stopping\n");
                hw.exit(3);
            }
            f.eip += 2;
        },
        14 => {
            const addr = hw.readCr2(); // the linear address that could not be translated
            if (!paging.in_demand_region(addr)) {
                hw.print("bm: unhandled page fault addr=0x{x:0>8} err=0x{x:0>8} eip=0x{x:0>8}\n", .{ addr, f.error_code, f.eip });
                hw.exit(2);
            }
            if (config.fault == .no_pf_map) return; // the control kernel: return without mapping; the access faults again, forever
            paging.map_page(addr);
            hw.print("bm: page fault addr=0x{x:0>8} err=0x{x:0>8} mapped\n", .{ addr, f.error_code });
        },
        else => {
            const n = if (f.vector < names.len) names[f.vector] else "reserved";
            hw.print("bm: unexpected exception {d} ({s}) error=0x{x:0>8} eip=0x{x:0>8}\n", .{ f.vector, n, f.error_code, f.eip });
            hw.exit(2);
        },
    }
}
