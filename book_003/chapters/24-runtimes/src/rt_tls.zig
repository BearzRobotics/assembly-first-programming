//! rt_tls: thread-local storage needs the runtime (section 24.4).  `threadlocal var` is addressed relative to the thread pointer
//! (the FS segment base on x86-64); the kernel starts a new process with that base at 0, so somebody has to build the TLS block first.
const rt = @import("rt");
const config = @import("config");

pub const panic = rt.panic;
pub export fn _start() callconv(.naked) noreturn {
    asm volatile (rt.start_asm
        :
        : [entry] "X" (&rt.Entry(main, .{ .tls = config.tls }).entry),
    );
}

threadlocal var counter: u32 align(16) = 7; // lives in the .tdata segment: its initial value is copied into each thread's TLS block

fn main(_: *const rt.Process) u8 {
    rt.print("counter starts at {d}\n", .{counter});
    counter += 1;
    rt.print("counter is now {d}\n", .{counter});
    return 0;
}
