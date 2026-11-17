//! Documentation exercise: man 7 pipe says a write of at most PIPE_BUF bytes is atomic. Two children write 4096-byte
//! records (all 'A' or all 'B') into one pipe; the parent reads and checks that no record is a mixture.
const std = @import("std");
const fdpass = @import("fdpass");
const sys = fdpass.sys;
const linux = sys.linux;

const record = 4096; // PIPE_BUF on Linux
const per_child = 2000;

pub fn main() !void {
    const fds = try sys.pipe();
    var pids: [2]i32 = undefined;
    for (0..2) |k| {
        pids[k] = try sys.fork();
        if (pids[k] == 0) {
            sys.close(fds[0]);
            var rec: [record]u8 = @splat(if (k == 0) 'A' else 'B');
            for (0..per_child) |_| {
                const n = sys.write(fds[1], &rec) catch sys.exit(1);
                if (n != record) sys.exit(2); // an atomic write is never partial
            }
            sys.exit(0);
        }
    }
    sys.close(fds[1]);
    var mixed: u32 = 0;
    var records: u32 = 0;
    var buf: [record]u8 = undefined;
    while (true) {
        var got: usize = 0;
        while (got < record) { // a read may return less than a record: assemble it
            const n = try sys.read(fds[0], buf[got..]);
            if (n == 0) break;
            got += n;
        }
        if (got == 0) break;
        records += 1;
        for (buf[0..got]) |c| if (c != buf[0]) {
            mixed += 1;
            break;
        };
    }
    for (pids) |p| _ = try sys.waitFor(p);
    sys.print("{d} records of {d} bytes read, {d} of them mixed\n", .{ records, record, mixed });
}
