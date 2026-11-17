//! green_demo: three green threads and a main thread, on the runtime of section 24.2.
const rt = @import("rt");
const green = @import("green");

pub const panic = rt.panic;
pub export fn _start() callconv(.naked) noreturn {
    asm volatile (rt.start_asm
        :
        : [entry] "X" (&rt.Entry(main, .{ .tls = false }).entry),
    );
}

fn worker(arg: usize) void {
    var step: usize = 1;
    while (step <= 3) : (step += 1) {
        rt.print("thread {d} (arg {d}) step {d}\n", .{ green.currentId(), arg, step });
        rt.flush();
        green.yield();
    }
}

var mailbox: ?u32 = null;

fn producer(_: usize) void {
    var n: u32 = 1;
    while (n <= 3) : (n += 1) {
        while (mailbox != null) green.yield(); // wait for the consumer: "blocking" is a loop that yields
        mailbox = n * 100;
        rt.print("producer put {d}\n", .{n * 100});
        rt.flush();
    }
}

fn consumer(_: usize) void {
    var got: u32 = 0;
    while (got < 3) {
        if (mailbox) |v| {
            rt.print("consumer took {d}\n", .{v});
            rt.flush();
            mailbox = null;
            got += 1;
        } else green.yield();
    }
}

fn main(p: *const rt.Process) u8 {
    green.init();
    if (p.arg(1)) |a| {
        if (a.len == 4 and a[0] == 'p') { // "pipe": the producer and consumer
            _ = green.spawn(&producer, 0) catch return 1;
            _ = green.spawn(&consumer, 0) catch return 1;
            green.joinAll();
            return 0;
        }
    }
    var i: usize = 0;
    while (i < 3) : (i += 1) _ = green.spawn(&worker, 10 * (i + 1)) catch return 1;
    green.joinAll();
    rt.print("all threads finished\n", .{});
    return 0;
}
