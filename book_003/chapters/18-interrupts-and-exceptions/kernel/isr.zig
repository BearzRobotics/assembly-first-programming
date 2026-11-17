//! Interrupt entry and exit: the one piece of the kernel that must be assembly, and why.
//! When the processor delivers an interrupt it pushes only the minimum (rip, cs, rflags, rsp, ss, sometimes an error code)
//! and jumps to the handler: it does not save the general registers. A Zig function would use those registers, so before ANY
//! compiled code may run, an assembly stub must save them, and it must restore them just before `iretq`. `callconv(.naked)`
//! tells Zig to emit no prologue and no epilogue at all: the body is exactly the assembly given.
const std = @import("std");
const config = @import("config");

/// What the stubs leave on the stack, lowest address first (the order is the reverse of the pushes).
pub const Frame = extern struct {
    r15: u64,
    r14: u64,
    r13: u64,
    r12: u64,
    r11: u64,
    r10: u64,
    r9: u64,
    r8: u64,
    rbp: u64,
    rdi: u64,
    rsi: u64,
    rdx: u64,
    rcx: u64,
    rbx: u64,
    rax: u64,
    vector: u64, // pushed by the per-vector stub
    error_code: u64, // pushed by the processor, or 0 pushed by the stub
    rip: u64, // from here on: pushed by the processor
    cs: u64,
    rflags: u64,
    rsp: u64,
    ss: u64,
};

comptime {
    std.debug.assert(@sizeOf(Frame) == 22 * 8);
    std.debug.assert(@offsetOf(Frame, "rip") == 17 * 8);
}

pub const Handler = *const fn (*Frame) callconv(.c) void;
pub const vectors = 48; // 0..31 processor exceptions, 32..47 the remapped interrupt controller (pic.zig)

/// Which exceptions push an error code. Intel's Table 7-1 lists 8, 10, 11, 12, 13, 14, 17 and 21; vectors 29 (#VC) and 30 (#SX)
/// are AMD's (they push one too), so this kernel lists them as well.
fn pushesErrorCode(v: u8) bool {
    return switch (v) {
        8, 10, 11, 12, 13, 14, 17, 21, 29, 30 => true,
        else => false,
    };
}

fn makeStub(comptime v: u8) *const fn () callconv(.naked) void {
    return &struct {
        fn stub() callconv(.naked) void {
            asm volatile (std.fmt.comptimePrint(
                    \\ {s}
                    \\ pushq ${d}
                    \\ jmp isr_common
                , .{ if (pushesErrorCode(v)) "" else "pushq $0", v }));
        }
    }.stub;
}

pub const stubs = blk: {
    var t: [vectors]*const fn () callconv(.naked) void = undefined;
    for (&t, 0..) |*slot, i| slot.* = makeStub(@intCast(i));
    break :blk t;
};

/// The code every stub jumps to: save everything, call the Zig dispatcher with a pointer to the saved registers, restore, return.
export fn isr_common() callconv(.naked) void {
    asm volatile (
        \\ pushq %%rax
        \\ pushq %%rbx
        \\ pushq %%rcx
        \\ pushq %%rdx
        \\ pushq %%rsi
        \\ pushq %%rdi
        \\ pushq %%rbp
        \\ pushq %%r8
        \\ pushq %%r9
        \\ pushq %%r10
        \\ pushq %%r11
        \\ pushq %%r12
        \\ pushq %%r13
        \\ pushq %%r14
        \\ pushq %%r15
        \\ movq %%rsp, %%rdi
        \\ cld
        \\ call dispatch
        \\ popq %%r15
        \\ popq %%r14
        \\ popq %%r13
        \\ popq %%r12
        \\ popq %%r11
        \\ popq %%r10
        \\ popq %%r9
        \\ popq %%r8
        \\ popq %%rbp
        \\ popq %%rdi
        \\ popq %%rsi
        \\ popq %%rdx
        \\ popq %%rcx
        \\ popq %%rbx
        \\ popq %%rax
    ++ (if (config.forget_addrsp) "" else "\n addq $16, %%rsp") ++
        \\
        \\ iretq
    );
}

var handlers: [vectors]?Handler = @splat(null);

pub fn register(vector: u8, h: Handler) void {
    handlers[vector] = h;
}

/// Called from isr_common with the saved registers. A handler may change the frame: `iretq` returns with those values.
export fn dispatch(frame: *Frame) callconv(.c) void {
    if (handlers[@intCast(frame.vector)]) |h| h(frame);
}
