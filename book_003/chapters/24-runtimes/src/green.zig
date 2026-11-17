//! green: cooperative threads in user space.  The kernel does not know they exist: one kernel thread runs all of them, and a thread
//! gives up the processor by calling `yield`, which swaps the stack pointer (section 24.6).
const std = @import("std");

pub const max_threads = 8;
pub const stack_size = 16 * 1024;

const State = enum { free, ready, done };

const Thread = struct {
    sp: usize = 0, // saved stack pointer while the thread is not running
    state: State = .free,
    entry: ?*const fn (usize) void = null,
    arg: usize = 0,
};

var threads: [max_threads]Thread = @splat(.{});
var stacks: [max_threads][stack_size]u8 align(16) = undefined;
var current: usize = 0; // thread 0 is the program's own stack: whoever called `init`

// The ONE piece of assembly: save the callee-saved registers of the running thread on its stack, store its stack pointer in *from,
// load the other thread's stack pointer, restore ITS registers and return into it.  Zig cannot express "return on a different stack".
// The System V ABI says a function may destroy rax, rcx, rdx, rsi, rdi, r8-r11 and the vector registers, so those need no saving:
// the caller of `green_switch` already assumes they are gone.  Only rbx, rbp and r12-r15 (and rsp) have to survive.
// It is written as module-level assembly because a `callconv(.naked)` function cannot be called from Zig code.
comptime {
    asm (
        \\ .text
        \\ .globl green_switch
        \\ .type green_switch, @function
        \\ green_switch:
        \\ pushq %rbp
        \\ pushq %rbx
        \\ pushq %r12
        \\ pushq %r13
        \\ pushq %r14
        \\ pushq %r15
        \\ movq %rsp, (%rdi)
        \\ movq %rsi, %rsp
        \\ popq %r15
        \\ popq %r14
        \\ popq %r13
        \\ popq %r12
        \\ popq %rbx
        \\ popq %rbp
        \\ retq
        \\ .size green_switch, .-green_switch
    );
}
extern fn green_switch(from: *usize, to: usize) callconv(.c) void;

pub fn init() void {
    threads = @splat(.{});
    threads[0].state = .ready;
    current = 0;
}

/// A new thread starts as if `green_switch` had saved it: six registers and a return address that points at `trampoline`.
pub fn spawn(entry: *const fn (usize) void, arg: usize) !usize {
    const id = for (threads[1..], 1..) |t, i| {
        if (t.state == .free or t.state == .done) break i;
    } else return error.TooManyThreads;
    const top = @intFromPtr(&stacks[id]) + stack_size; // 16-byte aligned
    const frame: [*]usize = @ptrFromInt(top - 8 * 8);
    frame[0] = 0; // r15
    frame[1] = 0; // r14
    frame[2] = 0; // r13
    frame[3] = 0; // r12
    frame[4] = 0; // rbx
    frame[5] = 0; // rbp
    frame[6] = @intFromPtr(&trampoline); // the return address green_switch will use
    frame[7] = 0; // a fake return address for trampoline itself: rsp is 8 mod 16 on entry, as after a call
    threads[id] = .{ .sp = @intFromPtr(frame), .state = .ready, .entry = entry, .arg = arg };
    return id;
}

fn trampoline() callconv(.c) noreturn {
    const t = &threads[current];
    t.entry.?(t.arg);
    t.state = .done;
    yield(); // never comes back: nobody runs a finished thread again
    unreachable;
}

/// Give the processor to the next ready thread (round robin).  Returns when the scheduler comes back to this thread.
pub fn yield() void {
    var next = current;
    var tries: usize = 0;
    while (tries < max_threads) : (tries += 1) {
        next = (next + 1) % max_threads;
        if (threads[next].state == .ready) break;
    } else {
        return; // nobody else to run (the caller is the only ready thread, or the caller is done and everything else is too)
    }
    const prev = current;
    current = next;
    green_switch(&threads[prev].sp, threads[next].sp);
}

/// Called from thread 0: run the others until all have finished.
pub fn joinAll() void {
    while (true) {
        var alive = false;
        for (threads[1..]) |t| {
            if (t.state == .ready) alive = true;
        }
        if (!alive) return;
        yield();
    }
}

pub fn currentId() usize {
    return current;
}
