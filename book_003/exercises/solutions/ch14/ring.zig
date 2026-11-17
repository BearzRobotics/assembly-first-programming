//! Challenge: a single-producer single-consumer ring buffer in shared memory, blocking with futexes.
//! The producer pushes N numbers; the consumer adds them up; the parent compares with the sum computed directly.
//! head and tail are free-running counters (items = tail - head); the slot of item k is k % capacity.
//! To sleep, a side sets its "sleeping" flag, looks ONCE MORE at the condition, and only then calls futex_wait:
//! the other side, after publishing, looks at the flag and wakes if it is set. Without the second look, a wake that
//! arrives between the check and the wait is lost and both sides sleep forever. The flag store, the publishing store
//! and the flag load are sequentially consistent (a full barrier on x86): without that a core may load the flag
//! before its own publishing store becomes visible.
const std = @import("std");
const fdpass = @import("fdpass");
const sys = fdpass.sys;
const linux = sys.linux;

const capacity = 1024;
const items: u32 = 2_000_000;

const Ring = extern struct {
    head: u32, // consumed so far
    tail: u32, // produced so far
    c_sleep: u32, // the consumer is (about to be) asleep waiting for tail to change
    p_sleep: u32, // the producer is (about to be) asleep waiting for head to change
    sum: u64,
    slots: [capacity]u32,
};

fn wait(addr: *u32, while_equal: u32) void {
    _ = linux.futex_4arg(addr, .{ .cmd = .WAIT, .private = false }, while_equal, null);
}

fn wake(addr: *u32) void {
    _ = linux.futex_3arg(addr, .{ .cmd = .WAKE, .private = false }, 1);
}

fn value(k: u32) u32 {
    return k *% 2654435761 +% 1;
}

fn push(r: *Ring, v: u32) void {
    const t = r.tail; // only the producer writes tail
    while (true) {
        const h = @atomicLoad(u32, &r.head, .acquire);
        if (t -% h < capacity) break;
        @atomicStore(u32, &r.p_sleep, 1, .seq_cst);
        const h2 = @atomicLoad(u32, &r.head, .seq_cst);
        if (t -% h2 == capacity) wait(&r.head, h2);
        @atomicStore(u32, &r.p_sleep, 0, .seq_cst);
    }
    r.slots[t % capacity] = v;
    @atomicStore(u32, &r.tail, t +% 1, .seq_cst);
    if (@atomicLoad(u32, &r.c_sleep, .seq_cst) != 0) wake(&r.tail);
}

fn pop(r: *Ring) u32 {
    const h = r.head; // only the consumer writes head
    while (true) {
        const t = @atomicLoad(u32, &r.tail, .acquire);
        if (t != h) break;
        @atomicStore(u32, &r.c_sleep, 1, .seq_cst);
        const t2 = @atomicLoad(u32, &r.tail, .seq_cst);
        if (t2 == h) wait(&r.tail, t2);
        @atomicStore(u32, &r.c_sleep, 0, .seq_cst);
    }
    const v = r.slots[h % capacity];
    @atomicStore(u32, &r.head, h +% 1, .seq_cst);
    if (@atomicLoad(u32, &r.p_sleep, .seq_cst) != 0) wake(&r.head);
    return v;
}

pub fn main() !void {
    const fd: i32 = @intCast(try sys.check(linux.memfd_create("ring", linux.MFD.CLOEXEC)));
    _ = try sys.check(linux.ftruncate(fd, 8192));
    const addr = try sys.check(linux.mmap(null, 8192, .{ .READ = true, .WRITE = true }, .{ .TYPE = .SHARED }, fd, 0));
    const r: *Ring = @ptrFromInt(addr);
    const pid = try sys.fork();
    if (pid == 0) {
        var sum: u64 = 0;
        for (0..items) |_| sum += pop(r);
        r.sum = sum;
        sys.exit(0);
    }
    var expect: u64 = 0;
    for (0..items) |k| {
        push(r, value(@intCast(k)));
        expect += value(@intCast(k));
    }
    _ = try sys.waitFor(pid);
    sys.print("{d} values through a {d}-slot ring, sum matches: {}\n", .{ items, capacity, r.sum == expect });
}
