# Chapter 27 — Reliability and Failure Handling

<!-- diagrams: 8 -->

**Prerequisites:** [Book 1, Chapter 22](../../../book_001/chapters/22-debugging/README.md) (debugging, `strace`), this book's Chapter 2 (the system-call interface and `errno`), Chapter 3 (Zig: error sets, `defer`, allocators), Chapter 5 (signals, `fork`), Chapter 10 (files and filesystems), Chapter 14 (pipes) and Chapter 15 (the supervisor: this chapter's watchdog is its small cousin). Zig 0.17.1 on Linux x86-64.

**By the end of this chapter you can:**
- Design an error set so that the compiler tells you when a caller forgot a case, and decide for each error whether to retry, wait, give up or fix the program.
- Order `defer` and `errdefer` so that a failure half-way through leaves nothing behind, and prove it with a failing allocator.
- Handle the calls that do less than you asked: short writes, short reads, `EINTR`, `EAGAIN`.
- Say exactly what `fsync` buys you, what a killed process loses and a power cut loses, and why those are different.
- Build a write-ahead log whose recovery is correct after a power cut at *any* byte, and prove it by cutting the power at every byte.
- Retry with exponential backoff and jitter, without sleeping in the tests.
- Shut a service down gracefully with a signal that cannot be missed, and watch a service that might hang.

## 27.1 Failure is the normal case

Every program in this book so far has mostly run the happy path. Systems software cannot. A disk fills up. A peer disappears halfway through a message. A signal arrives in the middle of a system call. The machine loses power between two writes. A service stops answering without exiting. None of these are rare enough to ignore if the software runs for months on many machines, and none of them can be handled by hoping.

This chapter sorts failures into the kinds that need different tools:

```text
  kind of failure                     who notices            tool in this chapter
  ---------------------------------   --------------------   ---------------------------------------
  a call returns an error             the caller             error sets, try/catch, classification
  memory or descriptors run out       the allocator / kernel errdefer + FailingAllocator
  a call does less than asked         nobody, unless you     loops on the return value
                                      look at the count
  the process dies                    the parent / the OS    graceful shutdown, recovery on start
  the machine loses power             nobody, until reboot   fsync + a log you can replay
  a peer goes silent                  nobody, ever           timeouts, heartbeats, a watchdog
```

The milestone is **`kvlog`**: a small key-value store whose only durable state is one file, a write-ahead log. Every section adds a piece of it or a test of it: the record format (§27.6), crash tests (§27.7), batching and `fsync` costs (§27.5), a `serve` mode that shuts down gracefully (§27.9), and a watchdog (§27.10). The point is not the store. The point is that every claim about what survives a crash is *tested by crashing*.

Throughout, I report what I ran. Where I could not test something (a real power cut, a failing disk) the text says so and says what stands in for it.

## 27.2 Errors are values with a type

In Zig an error is a value from an *error set*, and a function that can fail returns `ErrorSet!T`. Chapter 3 introduced them; here is what they are for. `src/sys.zig` wraps the handful of system calls this chapter needs and turns the kernel's `-errno` into one named set:

<!-- listing: src/sys.zig:7-38 -->
```zig
pub const Error = error{
    AccessDenied,
    NotFound,
    Exists,
    NoSpace,
    IoError,
    Interrupted,
    WouldBlock,
    BrokenPipe,
    BadDescriptor,
    InvalidArgument,
    TooManyOpenFiles,
    Unexpected,
};

pub fn check(rc: usize) Error!usize {
    return switch (linux.errno(rc)) {
        .SUCCESS => rc,
        .ACCES, .PERM, .ROFS => error.AccessDenied,
        .NOENT => error.NotFound,
        .EXIST => error.Exists,
        .NOSPC, .DQUOT => error.NoSpace,
        .IO => error.IoError,
        .INTR => error.Interrupted,
        .AGAIN => error.WouldBlock,
        .PIPE => error.BrokenPipe,
        .BADF => error.BadDescriptor,
        .INVAL => error.InvalidArgument,
        .MFILE, .NFILE => error.TooManyOpenFiles,
        else => error.Unexpected,
    };
}
```

Two choices matter. First, the set is **closed and small**: twelve names, and `else => error.Unexpected` catches anything the kernel might say that the program does not know, so a new `errno` never silently becomes a wrong error. Second, several `errno` values share one name (`ACCES`, `PERM` and `ROFS` all become `AccessDenied`) because callers decide by *what to do*, not by which of the kernel's numbers came back.

What to do is the real question, and `errdemo` shows how to make the compiler help:

<!-- listing: src/errdemo.zig:12-28 -->
```zig
/// No `else` branch: if `sys.Error` gains a member this function stops compiling, and that is the point.
fn describe(e: sys.Error) []const u8 {
    return switch (e) {
        error.AccessDenied => "permission problem (do not retry)",
        error.NotFound => "no such file (do not retry)",
        error.Exists => "already there",
        error.NoSpace => "the disk is full (retry later, or give up)",
        error.IoError => "the hardware reported a failure",
        error.Interrupted => "a signal arrived (retry at once)",
        error.WouldBlock => "not ready (wait, then retry)",
        error.BrokenPipe => "the reader is gone",
        error.BadDescriptor => "a bug in this program",
        error.InvalidArgument => "a bug in this program",
        error.TooManyOpenFiles => "descriptor limit reached",
        error.Unexpected => "an errno this program does not know",
    };
}
```

There is no `else` branch. If somebody adds a thirteenth name to `sys.Error`, this function stops compiling until it says what to do about it. That is the cheapest reliability feature Zig has, and it only works if you resist the temptation to write `else`. The program's output:

<!-- run: ./zig-out/bin/errdemo | sed -n 1,4p -->
```console
$ ./zig-out/bin/errdemo | sed -n 1,4p
sys.Error has 12 members; first: WouldBlock, last: TooManyOpenFiles
describe(error.Interrupted) = a signal arrived (retry at once)
describe(error.NoSpace)     = the disk is full (retry later, or give up)
@errorName(error.StepFailed) = StepFailed
```

The count (12) is read from the type itself with `@typeInfo(sys.Error).error_set.error_names`; in Zig 0.17.1 that field is an *optional* slice, hence the `.?` in the source.

A classification worth memorising, because §27.8 builds on it:

| the error says | the caller should | example |
|---|---|---|
| it was interrupted (`Interrupted`) | repeat the call at once | a signal arrived |
| it is not ready or not now (`WouldBlock`, `NoSpace`) | wait, then repeat, a bounded number of times | a full pipe, a full disk |
| it will not get better (`AccessDenied`, `NotFound`) | give up and say why | wrong permissions |
| the *program* is wrong (`BadDescriptor`, `InvalidArgument`) | stop and fix the code | a closed descriptor used again |

The first row is a good example of *error handling as part of an interface*: `sys.writeAll` (below) handles it so that no caller has to.

> **Look it up.** The Zig language reference, section "Errors" (it ships with the compiler: look in the `doc/` directory next to `zig`; `zig env` prints where the compiler lives). It defines error sets, `try`, `catch`, error return traces and the merging operator `||` that `wal.zig` uses to build `Store.Error = File.Error || error{...}`.

## 27.3 Cleaning up: `defer`, `errdefer`, and what a failing allocator shows

`defer` runs when its scope ends, on every path. `errdefer` runs only when the function returns an error. Both run in the reverse order of their appearance, so cleanup unwinds exactly as setup wound up. `errdemo` has a three-step pipeline that fails at a chosen step:

<!-- listing: src/errdemo.zig:31-45 -->
```zig
fn step(w: *Writer, name: []const u8, fail_at: u8, n: u8) !void {
    say(w, "  do {s}", .{name});
    if (fail_at == n) return error.StepFailed;
}

fn pipeline(w: *Writer, fail_at: u8) !void {
    defer say(w, "  (defer) leaving pipeline", .{});
    try step(w, "A", fail_at, 1);
    errdefer say(w, "  (errdefer) undo A", .{});
    try step(w, "B", fail_at, 2);
    errdefer say(w, "  (errdefer) undo B", .{}); // 0.17.1 has no `errdefer |err|` form: the error is not available here
    try step(w, "C", fail_at, 3);
    errdefer say(w, "  (errdefer) undo C", .{});
    say(w, "  all steps done", .{});
}
```

and the order in which things happen is the whole lesson:

<!-- run: ./zig-out/bin/errdemo | sed -n 5,28p -->
```console
$ ./zig-out/bin/errdemo | sed -n 5,28p
pipeline, failing at step 0:
  do A
  do B
  do C
  all steps done
  (defer) leaving pipeline
pipeline, failing at step 3:
  do A
  do B
  do C
  (errdefer) undo B
  (errdefer) undo A
  (defer) leaving pipeline
  returned error.StepFailed
pipeline, failing at step 2:
  do A
  do B
  (errdefer) undo A
  (defer) leaving pipeline
  returned error.StepFailed
pipeline, failing at step 1:
  do A
  (defer) leaving pipeline
  returned error.StepFailed
```

Read the case "failing at step 3". Step C failed *before* its `errdefer` was registered, so only A and B are undone, B first. That is the rule to carry away: **an `errdefer` protects a resource only from the line after it.** Put it immediately after the acquisition and before anything that can fail.

Zig 0.17.1 has one limitation that I tripped over: the older form `errdefer |err| ...` that gave the cleanup code the error value is gone from the grammar in the language reference that ships with 0.17.1 (`errdefer BlockExprStatement`). If the cleanup must know which error happened, catch it explicitly (`x() catch |e| { cleanup(e); return e; }`).

The second half of `errdemo` builds a `Widget` out of three allocations, each guarded by an `errdefer`, and makes the *n*-th allocation fail using the standard library's failing allocator:

<!-- run: ./zig-out/bin/errdemo | sed -n 29,32p -->
```console
$ ./zig-out/bin/errdemo | sed -n 29,32p
Widget.init, allocation 0 fails: error.OutOfMemory; allocated 0 bytes, freed 0 bytes
Widget.init, allocation 1 fails: error.OutOfMemory; allocated 16 bytes, freed 16 bytes
Widget.init, allocation 2 fails: error.OutOfMemory; allocated 48 bytes, freed 48 bytes
Widget.init, allocation 3 fails: succeeded (only 3 allocations are made)
```

"Allocated 48 bytes, freed 48 bytes" is the check that matters: whichever allocation fails, everything already allocated was freed. `std.testing.FailingAllocator` counts allocations and fails the one you name. Section 27.11 turns this into a test that tries *every* failure point automatically.

## 27.4 Calls that do less than you asked

`write(fd, buf, n)` returns how many bytes it moved. For a regular file that is almost always `n`; for a pipe, a socket or a terminal it can be less, and a program that ignores the return value loses data only when the system is busy, which is the worst time to learn it. `read` returns what is available, not what you asked for. A blocked call can be interrupted by a signal and return `EINTR`. `shortio` makes each of these happen on purpose:

<!-- listing: src/shortio.zig:50-59 -->
```zig
    // 1. a write to a pipe that is full of room is still short: it stops where the pipe's buffer ends
    const p = try nonblockingPipe();
    const cap = try sys.check(linux.fcntl(p[0], linux.F.GETPIPE_SZ, 0));
    const big = try alloc.alloc(u8, 1 << 20);
    defer alloc.free(big);
    @memset(big, 'x');
    const n1 = try sys.write(p[1], big);
    say(w, "write of {d} bytes returned {d}; the pipe holds {d}; equal: {}", .{ big.len, n1, cap, n1 == cap });
    // 2. and now the pipe is full: nothing at all fits
    if (sys.write(p[1], "y")) |_| say(w, "second write: accepted", .{}) else |e| say(w, "second write: error.{s}", .{@errorName(e)});
```

<!-- run: ./zig-out/bin/shortio -->
```console
$ ./zig-out/bin/shortio
write of 1048576 bytes returned 65536; the pipe holds 65536; equal: true
second write: error.WouldBlock
filled a fresh pipe with 65436 of 65536 bytes
write of 4096 into 100 free bytes: error.WouldBlock (all or nothing)
write of 100 into 100 free bytes: returned 100; the pipe is full now
after reading 4096 bytes, write of 5000 returned 4096 (cut short: only one buffer was free)
read(100) after writes of 10 and 20 bytes returned 30
blocking read on an empty pipe, a timer fires after 20 ms: error.Interrupted, handler ran: true
streamed 1048576 bytes through a pipe that holds 65536: the reader got 1048576, checksums equal: true, needed more than one write: true
```

What the numbers say:

- A pipe holds 65,536 bytes (16 pages) by default. A single `write` of 1 MiB into a non-blocking pipe returned exactly the capacity, no error. The next write failed with `WouldBlock` (`EAGAIN`).
- Up to `PIPE_BUF` (4,096 on Linux) bytes a pipe write is **atomic**: with only 100 bytes free, a 4,096-byte write failed *entirely* instead of writing the 100 that fit. A 100-byte write succeeded. A larger write is allowed to be cut short, and was: with one 4,096-byte buffer free, a 5,000-byte write returned 4,096.
- `read(100)` after writes of 10 and 20 bytes returned 30: everything that was there, not what was asked.
- A signal handler installed without `SA_RESTART` made a blocked `read` fail with `Interrupted` (`EINTR`), and the handler had run.
- The last line streams a megabyte through the small pipe with a reader thread: the loop that makes it correct needed more than one `write`, and every byte arrived.

<!-- expect: ./zig-out/bin/shortio | head -1 => returned 65536 -->

That loop is `sys.writeAll`, which every write in this chapter goes through:

<!-- listing: src/sys.zig:74-83 -->
```zig
/// Write all of `bytes`, repeating after a short write and after EINTR (a write may do either; see section 27.4).
pub fn writeAll(fd: Fd, bytes: []const u8) Error!void {
    var done: usize = 0;
    while (done < bytes.len) {
        done += write(fd, bytes[done..]) catch |e| switch (e) {
            error.Interrupted => continue,
            else => return e,
        };
    }
}
```

It repeats after a short write and after `Interrupted`, and returns every other error. For *non-blocking* descriptors the exercise in §27.12 adds the third case, waiting with `poll` after `WouldBlock`. Reading is the same story: loop until you have the bytes you need, and treat a return of 0 as end of input.

```text
   write(fd, buf, 1000)                    what can come back
   +-----------------+
   | your 1000 bytes |  ---->   1000                       done
   +-----------------+          0 < n < 1000   short       repeat with buf[n..]
                                -1, EINTR                   repeat the same call
                                -1, EAGAIN                  non-blocking and full: poll, then repeat
                                -1, anything else           a real failure: return it
```

> **Look it up.** `man 2 write` (return value, "partial write"), `man 7 pipe` (sections "Pipe capacity" and "I/O on pipes": `PIPE_BUF`, atomicity, `O_NONBLOCK`), `man 7 signal` (what `SA_RESTART` restarts). The documentation exercise in §27.12 turns the pipe page into experiments.

## 27.5 What "durable" means

When `write` returns, the bytes are not on the disk. They are in the kernel's memory (the *page cache*), and the kernel writes them out later. That has two consequences that people mix up all the time:

```text
   your variable ──► your program's own buffer ──► kernel page cache ──► disk's own cache ──► the medium
                      (lost if the process       (survives the process   (lost on power cut  (survives)
                       dies: kill -9)             dying; lost on a        unless the disk is
                                                  power cut)              told to flush)
                     fsync(fd) asks the kernel to push everything for this file down to the medium
```

- **A process crash is not a power cut.** If the program is killed after `write` returned, the kernel still has the bytes and will write them. What a killed process loses is what it kept in *its own* buffers.
- **A power cut loses everything that did not reach the medium**, in an order and at a granularity you do not control.
- `fsync(fd)` is the request "do not return until everything written to this file is durable". It is slow compared with `write` (I did not measure it here: Chapter 28 shows how), which is why batching matters.
- **Creating or renaming a file changes a directory, and the directory is a file too.** `man 2 fsync` says that calling `fsync` on the file "does not necessarily ensure that the entry in the directory containing the file has also reached disk" and that for that an explicit `fsync` on a descriptor for the directory is needed. §27.12 uses this.

The directory point has a standard consequence, the **atomic replace** of a whole file, used for configuration files and for compaction (Exercise 4 and the challenge):

```text
   1. write new contents to  config.tmp   |  a crash here: config is untouched
   2. fsync(config.tmp)                   |  the data is on the medium before any name points at it
   3. rename(config.tmp, config)          |  atomic: a reader sees the old file or the new one, never a mix
   4. fsync(directory)                    |  the rename itself is now durable
   skip step 2 and a crash can leave config pointing at a file whose data never arrived
```

`kvlog` takes a `--commit-every N` option: the store keeps records in its own buffer and writes and `fsync`s them every N operations. `strace` shows what that costs in calls (ten `put`s each time, `fsyncs.sh` pipes them into `kvlog serve`):

<!-- run: ./fsyncs.sh 1 -->
```console
$ ./fsyncs.sh 1
commit-every 1: 10 fsync calls for 10 puts
```
<!-- run: ./fsyncs.sh 4 -->
```console
$ ./fsyncs.sh 4
commit-every 4: 3 fsync calls for 10 puts
```
<!-- run: ./fsyncs.sh 1000 -->
```console
$ ./fsyncs.sh 1000
commit-every 1000: 1 fsync calls for 10 puts
```

One call per operation is the safest: an acknowledged `put` is on the medium. Every 4 is cheaper and means that up to 3 acknowledged operations can be lost; the third call is the final flush when the server ends. With a huge batch there is exactly one, at the end. **A durability setting is a promise about what you may lose**, and the next sections make that promise checkable.

What `fsync` cannot promise: that the *disk* did what it said. Drives and controllers have their own caches and some lie. This chapter assumes the hardware honours a flush and does not test otherwise: I had nothing to test it on.

## 27.6 A write-ahead log

A write-ahead log (WAL) is the simplest durable structure there is: to change the data, first *append a record describing the change* to a log and make it durable; the in-memory state is a cache of the log. After a crash, read the log from the start and apply every record: you get the state back. `kvlog`'s record is:

```text
    offset  0        4        8     9       11          11+k
            +--------+--------+-----+-------+-----------+-----------+
            | len    | crc32  | kind| klen  | key       | value     |
            | u32 LE | u32 LE | u8  | u16 LE| klen bytes| the rest  |
            +--------+--------+-----+-------+-----------+-----------+
            |<-- 8-byte header -->|<------ payload: len bytes ------>|
            crc32 covers the payload.   kind 1 = put, 2 = delete.
```

Here is a real one. Four operations, then the file:

<!-- run: sh demos/basic.sh -->
```console
$ sh demos/basic.sh
$ kvlog put out/basic.kv name widget
$ kvlog put out/basic.kv size 42
$ kvlog put out/basic.kv name gadget
$ kvlog del out/basic.kv size
$ kvlog dump out/basic.kv
name=gadget
$ kvlog recover out/basic.kv
records 4, kept 74 bytes, truncated 0 bytes (clean)
$ xxd out/basic.kv
00000000: 0d00 0000 076c 89f3 0104 006e 616d 6577  .....l.....namew
00000010: 6964 6765 7409 0000 0000 8fcf 5501 0400  idget.......U...
00000020: 7369 7a65 3432 0d00 0000 5d25 2fc0 0104  size42....]%/...
00000030: 006e 616d 6567 6164 6765 7407 0000 0037  .namegadget....7
00000040: 77e6 4702 0400 7369 7a65                 w.G...size
```

Reading the hex: the first record starts `0d00 0000` (payload length 13), then `076c 89f3` (the CRC-32 of the payload, `0xf3896c07`), then `01` (put), `0400` (key length 4), `6e616d65` (`name`) and `776964676574` (`widget`): 1 + 2 + 4 + 6 = 13. The second record is `size=42`. The third overwrites `name` with `gadget` (appended: the log never edits), and the fourth, `02 0400 73697a65`, deletes `size` and carries no value. The log is 74 bytes and holds one live key. The log is an *append-only history*; the store is what you get by replaying it.

Recovery is the loop in `Store.open`:

<!-- listing: src/wal.zig:60-89 -->
```zig
            while (off < data.len) {
                if (data.len - off < header_len) {
                    reason = .torn_header;
                    break;
                }
                const len = std.mem.readInt(u32, data[off..][0..4], .little);
                const crc = std.mem.readInt(u32, data[off + 4 ..][0..4], .little);
                if (len < 3 or len > 3 + max_key + max_value) {
                    reason = .bad_length;
                    break;
                }
                if (data.len - off - header_len < len) {
                    reason = .torn_payload;
                    break;
                }
                const payload = data[off + header_len ..][0..len];
                if (verify_crc and std.hash.Crc32.hash(payload) != crc) {
                    reason = .bad_crc;
                    break;
                }
                const kind = payload[0];
                const klen = std.mem.readInt(u16, payload[1..3], .little);
                if (3 + klen > payload.len or klen == 0 or (kind != kind_put and kind != kind_del)) {
                    reason = .bad_record;
                    break;
                }
                try self.applyMem(kind, payload[3..][0..klen], payload[3 + klen ..]);
                self.report.records += 1;
                off += header_len + len;
            }
```

and it distinguishes every way a log can end badly:

```text
   what the scan finds at `off`                     verdict            what open does
   ----------------------------------------------   ----------------   --------------------------------
   fewer than 8 bytes left                          torn_header        cut the tail off
   len < 3 or absurdly large                        bad_length         cut the tail off
   fewer than len payload bytes left                torn_payload       cut the tail off
   crc32(payload) != crc                            bad_crc            cut the tail off
   payload does not parse (kind, key length)        bad_record         cut the tail off
   exactly at the end of the file                   clean              nothing to do
```

"Cut the tail off" is `ftruncate` to the end of the last good record, followed by `fsync`: otherwise new records would be appended *after* garbage and the next recovery would stop at the garbage again. Two details deserve a sentence each. A payload is at least 3 bytes, so **a header of all zeros can never be a valid record**: filesystems may extend a file and expose zeros where the data had not arrived. And the checksum is what separates "a record that arrived whole" from "a record whose header arrived but whose payload did not"; §27.7 proves that by switching it off.

Here is a torn write for real. `--crash-after-bytes 10` makes `kvlog` hand only 10 bytes of the next record to the operating system and then stop on the spot, with no flush and no cleanup (exit status 99), which is how the file looks after a power cut in the middle of a write:

<!-- run: sh demos/torn.sh -->
```console
$ sh demos/torn.sh
$ kvlog put out/torn.kv alpha one
$ kvlog put out/torn.kv beta two --crash-after-bytes 10
(exit status 99)
$ kvlog recover out/torn.kv
records 1, kept 19 bytes, truncated 10 bytes (torn_payload)
$ kvlog recover out/torn.kv
records 1, kept 19 bytes, truncated 0 bytes (clean)
$ kvlog dump out/torn.kv
alpha=one
```

The first `recover` found a torn record, reported `torn_payload`, and removed those 10 bytes; the second found a clean file. The dump never showed half a record.

The order of operations inside `put` is where reliability is won or lost:

<!-- listing: src/wal.zig:133-154 -->
```zig
        fn mutate(self: *Self, kind: u8, key: []const u8, value: []const u8) Error!void {
            if (self.poisoned) return error.StoreFailed;
            if (key.len == 0) return error.EmptyKey;
            if (key.len > max_key) return error.KeyTooLong;
            if (value.len > max_value) return error.ValueTooLong;
            // 1. everything that can fail for lack of memory happens first and changes nothing
            const rec_len = header_len + 3 + key.len + value.len;
            try self.pending.ensureUnusedCapacity(self.alloc, rec_len);
            try self.applyMem(kind, key, value); // 2. all-or-nothing in memory
            // 3. from here on nothing can fail until the flush: the record goes into memory we already reserved
            const start = self.pending.items.len;
            self.pending.items.len += rec_len;
            const rec = self.pending.items[start..];
            std.mem.writeInt(u32, rec[0..4], @intCast(rec_len - header_len), .little);
            rec[8] = kind;
            std.mem.writeInt(u16, rec[9..11], @intCast(key.len), .little);
            @memcpy(rec[11..][0..key.len], key);
            @memcpy(rec[11 + key.len ..][0..value.len], value);
            std.mem.writeInt(u32, rec[4..8], std.hash.Crc32.hash(rec[header_len..]), .little);
            self.pending_ops += 1;
            if (self.pending_ops >= self.commit_every) try self.flush();
        }
```

1. Everything that can fail for lack of memory happens first and changes nothing: reserve room in the log buffer.
2. Apply the change to the in-memory map. `applyMem` is all-or-nothing: it reserves, allocates the copies, and only then commits, so an `OutOfMemory` leaves the old value in place (§27.11 tests this).
3. From here nothing can fail until the flush, because the record is written into memory reserved in step 1.
4. Flush when the batch is full. If the flush fails, `Store.flush` marks the store **poisoned**: from then on every operation returns `StoreFailed`. After a failed `fsync` the program cannot know which of its writes are on the medium, so continuing as if nothing happened would build on sand. The only safe move is to stop writing and recover from what the disk says (reopen the file). The test that does this is in §27.7.

## 27.7 Testing crash consistency without pulling the plug

I cannot cut the power on this machine a few thousand times, and a test that cannot be repeated proves little. The store is generic over a `File`, and `src/simdisk.zig` provides a file that lives in memory with exactly the two states of §27.5: bytes handed to the OS (`pending`) and bytes that reached the medium (`durable`; `sync` moves everything across). `SimDisk.image(keep, zero_rest)` answers "what is on the medium after a power cut that let the first `keep` pending bytes through?".

With that, the strongest test is also the simplest: run a fixed script of eleven operations (overwrites, deletes, a delete of a missing key, a key that comes back), then **cut the power after every byte of the log** and check recovery:

<!-- listing: src/wal_test.zig:96-118 -->
```zig
test "power cut after every byte of the log: recovery gives exactly the complete records" {
    const a = testing.allocator;
    var ends: [script.len]usize = undefined;
    const log = try buildLog(a, &ends);
    defer a.free(log);
    var c: usize = 0;
    while (c <= log.len) : (c += 1) {
        // (a) the log simply ends after c bytes; (b) the file is full length but everything after c reads as zeros
        for ([_]bool{ false, true }) |zeros| {
            const img = try a.dupe(u8, log[0..]);
            defer a.free(img);
            const image = if (zeros) blk: {
                @memset(img[c..], 0);
                break :blk img;
            } else img[0..c];
            const got = try recoverFrom(Store, a, image);
            defer a.free(got);
            const want = try model(a, complete(&ends, c));
            defer a.free(want);
            try testing.expectEqualStrings(want, got);
        }
    }
}
```

For each cut point *c* the expected state is computed independently from the script: the state after the last record that ends at or before *c*. Two models of the cut are tried: the file simply ends at *c*, or it keeps its full length with everything after *c* reading as zeros.

```text
   log:   |--rec 1--|--rec 2--|--rec 3--|--rec 4--| ...
   cut:                          ^ c
   expected state = records 1 and 2 (their end offsets are <= c); record 3 is torn and must vanish
   checked for EVERY c from 0 to the length of the log, in both models
```

The next test earns the checksum its place. Take a cut *inside* a record, but keep the file length and zero only the part that "never arrived", so the header is intact and the length field is plausible. With the checksum, recovery drops the record. With the checksum switched off (`Store(SimDisk, false)`) at least one of those cuts is applied as if it were whole: that is the **control**, a deliberately broken variant that the test requires to fail:

<!-- listing: src/wal_test.zig:120-144 -->
```zig
test "a record whose size reached the disk but whose payload did not is caught by the checksum" {
    const a = testing.allocator;
    var ends: [script.len]usize = undefined;
    const log = try buildLog(a, &ends);
    defer a.free(log);
    var bad_without_crc: usize = 0;
    var c: usize = 0;
    while (c < log.len) : (c += 1) {
        const k = complete(&ends, c);
        const end = ends[k]; // the record that was being written when the power went
        const img = try a.dupe(u8, log[0..end]);
        defer a.free(img);
        @memset(img[c..end], 0); // header present (when c is past it), the rest of that record never arrived
        const want = try model(a, k);
        defer a.free(want);
        const with = try recoverFrom(Store, a, img);
        defer a.free(with);
        try testing.expectEqualStrings(want, with);
        const without = try recoverFrom(StoreNoCrc, a, img);
        defer a.free(without);
        if (!std.mem.eql(u8, want, without)) bad_without_crc += 1;
    }
    // the control: with the checksum switched off, at least one of those torn records is applied as if it were whole
    try testing.expect(bad_without_crc > 0);
}
```

The other tests: a flipped bit in the middle of the log stops recovery at that record, and everything after it is lost too (a deliberate choice: after damage you cannot trust what follows; a production system might report it and keep the later records, which is a different design); a power cut with a batch size of 4 never loses an operation that was synced; and a **failing `fsync`** poisons the store and reopening recovers a whole prefix of the script. The file has this many tests, plus four in `retry.zig`:

<!-- expect: grep -c '^test ' src/wal_test.zig => 8 -->

They all run in `zig build test`, with no files and no sleeping. What they cannot show is the real kernel's behaviour, so the same idea is repeated against the real binary. `crashfuzz.py` generates random operation lists and feeds them to `kvlog serve --commit-every N --crash-after-bytes C` with a random *C*, so the process dies mid-write at a random byte. Then `kvlog recover` must report exactly the torn tail and `kvlog dump` must equal the state after the last complete record:

<!-- run: python3 -I crashfuzz.py 150 -->
```console
$ python3 -I crashfuzz.py 150
150 random power cuts: 150 recovered exactly the complete records, 0 did not
```

The oracle in `crashfuzz.py` knows only the record format (8 + 3 + key + value bytes per record). To see that the harness can fail, run it against a deliberately wrong oracle that counts the torn record as written:

<!-- run: python3 -I crashfuzz.py --control 150 -->
```console
$ python3 -I crashfuzz.py --control 150
control: the wrong oracle disagreed with the real store in 141 of 150 cases
```

(The wrong oracle still agrees with the real store in the remaining few cases. I did not investigate each one; a torn record whose application would not have changed the state, such as a delete of a key that is absent, is one reason it can.)

What this proves and what it does not. It proves the recovery logic is right for *prefixes* of the write stream: the failure model "the disk keeps the first *c* bytes, perhaps with zeros after". Real disks can also reorder writes between syncs and keep a later page while losing an earlier one. The batching test samples a prefix of the unsynced bytes only; I did not build a reordering model, so a bug that needs reordering to show would pass these tests.

## 27.8 Timeouts, retries and backoff

Some failures are transient: a connection refused while a server restarts, a full disk someone is cleaning. Retrying is right, but *how* matters. Retrying at once, forever, from a thousand clients turns a short outage into a long one. The standard remedy is **exponential backoff with jitter**: wait base, then 2×base, then 4×base, up to a cap, and choose each wait at random between zero and that ceiling so the clients spread out.

`src/retry.zig` has the policy and, because sleeping in tests is slow and flaky, takes the clock as a parameter:

<!-- listing: src/retry.zig:24-31 -->
```zig
pub fn delay(p: Policy, attempt: u32, rng: std.Random) u64 {
    const shift: u6 = @intCast(@min(attempt - 1, 40));
    const ceiling = @min(p.cap_ns, std.math.mul(u64, p.base_ns, @as(u64, 1) << shift) catch p.cap_ns);
    return switch (p.jitter) {
        .none => ceiling,
        .full => rng.uintAtMost(u64, ceiling),
    };
}
```

`retrydemo` prints the schedule for base 10 ms and cap 1 second, once without jitter and with three seeds of the random generator:

<!-- run: ./zig-out/bin/retrydemo -->
```console
$ ./zig-out/bin/retrydemo
no jitter        10   20   40   80  160  320  640 1000  (ms, retries 1..8)
full, seed 1      8   14    4   59   29  188  631  523  (ms, retries 1..8)
full, seed 2      7   10   26   23   78  246  215  741  (ms, retries 1..8)
full, seed 3      0   12   34   67  100   35  115  624  (ms, retries 1..8)
service up on the 4th try: 4 attempts, success: true, would have slept 70 ms
service never up: 5 attempts, then error.ConnectionRefused; would have slept 150 ms
permission denied: 1 attempt, error.AccessDenied (permanent errors are not retried)
```

(The random rows depend on Zig 0.17.1's default generator and the seeds; they are reproducible on this version, not a property of the algorithm.) The last three lines run the retry loop against a fake service and a fake sleeper that only adds up the time: a service that comes up on the fourth try would have been waited for 70 ms (10 + 20 + 40); one that never comes up is abandoned after five attempts; and an `AccessDenied` is **not retried at all**, because retrying a permanent error only delays the report.

Three rules the code does not enforce, so you must:

1. **Bound everything**: attempts, total time, and the cap. An unbounded retry is a hang with extra steps.
2. **Retry only idempotent operations**, or operations you made idempotent (a request id the server de-duplicates). Retrying `put name widget` is safe; retrying "add 1 to the counter" after a timeout may add 2.
3. **A timeout is a decision, not a fact.** When a call times out you do not know whether it happened. The WAL's answer is that recovery decides what happened by reading the log.

For a real wait on a descriptor the primitive is `poll` with a timeout (Chapter 13 used it); `kvlog watch` in §27.10 uses it to wait for a heartbeat.

## 27.9 Shutting down gracefully

A service gets `SIGTERM` when it should stop: from the supervisor of Chapter 15, from `systemd`, from the operator's `kill`. A *graceful* shutdown finishes the operation in progress, flushes what is buffered, and exits with status 0. The signal can arrive at any instant, including between "check the stop flag" and "start waiting for input", and a handler that only sets a flag can miss it:

```text
   handler sets a flag                         signalfd + poll
   ------------------------------------        ------------------------------------
   while (!stop) {                             block SIGTERM and SIGINT (sigprocmask)
       ...                                     fd = signalfd(mask)
       <-- SIGTERM arrives HERE: flag set,     loop: poll({stdin, fd})
           but nothing wakes the read below       fd readable -> a signal arrived: stop
       n = read(stdin)   -- blocks forever        stdin readable -> handle input
   }                                           no gap: the signal waits in the descriptor
```

`kvlog serve` uses the right-hand design:

<!-- listing: src/kvlog.zig:122-163 -->
```zig
fn serve(alloc: std.mem.Allocator, out: *std.Io.Writer, store: *Store) !u8 {
    var set = linux.sigemptyset();
    linux.sigaddset(&set, .TERM);
    linux.sigaddset(&set, .INT);
    _ = try sys.check(linux.sigprocmask(linux.SIG.BLOCK, &set, null));
    const sfd: sys.Fd = @intCast(try sys.check(linux.signalfd(-1, &set, linux.SFD.CLOEXEC)));
    try out.writeAll("ready\n");
    try out.flush();

    var line: std.ArrayList(u8) = .empty;
    defer line.deinit(alloc);
    var buf: [4096]u8 = undefined;
    var why: []const u8 = "eof";
    var fds = [_]linux.pollfd{
        .{ .fd = 0, .events = linux.POLL.IN, .revents = 0 },
        .{ .fd = sfd, .events = linux.POLL.IN, .revents = 0 },
    };
    loop: while (true) {
        const rc = linux.poll(&fds, 2, -1);
        if (linux.errno(rc) == .INTR) continue;
        _ = try sys.check(rc);
        if (fds[1].revents & linux.POLL.IN != 0) { // a signal arrived: stop reading, finish what we have
            var si: linux.signalfd_siginfo = undefined;
            _ = try sys.read(sfd, std.mem.asBytes(&si));
            why = if (si.signo == @intFromEnum(linux.SIG.TERM)) "SIGTERM" else "SIGINT";
            break :loop;
        }
        if (fds[0].revents & (linux.POLL.IN | linux.POLL.HUP) != 0) {
            const n = try sys.read(0, &buf);
            if (n == 0) break :loop; // end of input
            try line.appendSlice(alloc, buf[0..n]);
            while (std.mem.indexOfScalar(u8, line.items, '\n')) |nl| {
                try command(alloc, out, store, line.items[0..nl]);
                line.replaceRange(alloc, 0, nl + 1, "") catch unreachable;
            }
            try out.flush();
        }
    }
    try store.flush();
    try out.print("bye ({s}): {d} records in the log\n", .{ why, store.map.count() });
    return 0;
}
```

It blocks `SIGTERM` and `SIGINT` so that they are *held* instead of delivered, turns them into a readable descriptor with `signalfd`, and waits for input and signals in a single `poll`. On a signal, or on end of input, it flushes the log and says goodbye. Now the difference between a process crash and a graceful stop, measured. `signals.py` sends ten `put`s to a server with `--commit-every 4`, waits for the tenth reply, then sends a signal:

<!-- run: python3 -I signals.py -->
```console
$ python3 -I signals.py
SIGTERM: exit status 0, server said 'bye (SIGTERM): 10 records in the log', 10 records in the file
SIGKILL: exit status -9, server said '', 8 records in the file
SIGKILL with --commit-every 1: 10 records in the file
```

- After `SIGTERM` the server flushed its two buffered operations, printed `bye`, and exited 0: ten records.
- After `SIGKILL` nothing ran. The eight operations that had been flushed are in the file; the two still in the server's own buffer are gone. The server told the client `ok` for them, so **an acknowledgement before the flush is a lie the store told**. That is the price of batching, now visible.
- With `--commit-every 1` a `SIGKILL` loses nothing: every acknowledged operation was written (and synced) before the reply.

Notice what `SIGKILL` did *not* do: it did not lose data that had already been `write`n, synced or not, because the kernel still held it. That is the §27.5 difference between a process crash and a power cut, seen from the other side. `SIGKILL` cannot be caught or blocked, so the store must be correct *without* a graceful shutdown. Graceful shutdown is an optimisation (nothing to recover, nothing lost); recovery is the guarantee.

## 27.10 A watchdog for a service that hangs

A process that *exits* is easy to notice: its parent gets `SIGCHLD` (Chapter 5) and the supervisor of Chapter 15 restarts it. A process that *hangs* is alive and useless. Nobody is told. The remedy is a **heartbeat**: the service proves it is making progress by sending a small message at a steady rate, and a watchdog that hears nothing for longer than a timeout declares it hung, kills it, and starts another.

```text
   watchdog                                          service (kvlog beat)
   --------                                          --------------------
   pipe(), fork(), exec ─────────────────────────►   attempt 1: beat . . . then hangs
   poll(pipe, 500 ms) ◄── "." ◄── "." ◄── "."
   poll(pipe, 500 ms) ... nothing for 500 ms
   kill(pid, SIGKILL); wait4()  ────────────────►   (gone)
   pipe(), fork(), exec ─────────────────────────►   attempt 2: same
   ...                                               attempt 3: beats, exits 0
   EOF on the pipe, exit status 0  =>  healthy
```

`kvlog beat BEATS UNTIL ATTEMPT` is the service: it writes a byte every 20 ms and, if its attempt number is below `UNTIL`, hangs after the last beat (a service that is broken until its third start). `kvlog watch TIMEOUT ATTEMPTS BEATS UNTIL` is the watchdog:

<!-- run: sh demos/watch.sh -->
```console
$ sh demos/watch.sh
$ kvlog watch 500 4 3 3
attempt 1: 3 heartbeats, then 500 ms of silence: killed with signal 9
attempt 2: 3 heartbeats, then 500 ms of silence: killed with signal 9
attempt 3: 3 heartbeats, exited with status 0: healthy
```

Three decisions inside it deserve names. **The heartbeat travels on a pipe the child inherits as its standard output**, so a dead child closes it and the watchdog gets end-of-file at once: no polling of `/proc`. **The timeout is far longer than the beat interval** (500 ms against 20 ms) because on a loaded machine a healthy service can be late, and a false kill is also an outage. **The kill is `SIGKILL`**: a hung process may ignore anything gentler. Whether a graceful `SIGTERM` came first, and for how long, is a policy: Chapter 15's `zsup` gives the service a window before the kill.

A heartbeat only proves the thread that sends it is running. A service whose heartbeat thread is fine while its worker is stuck passes the test and is useless. Make the heartbeat *depend on progress* (send it from the loop that does the work), or have the watchdog send a request and wait for the answer. That is a design choice I describe but did not build here.

## 27.11 Testing the failure paths

Code that handles failure is code that rarely runs, so it is where bugs hide. Two techniques in this chapter test it systematically.

**Fail every allocation.** `std.testing.checkAllAllocationFailures` runs a function once to count its allocations, then runs it again once per allocation with that allocation failing, and demands that the function either succeeds or returns `OutOfMemory`, and leaks nothing:

<!-- listing: src/wal_test.zig:235-246 -->
```zig
fn scenario(a: std.mem.Allocator) !void {
    var disk = SimDisk.init(a);
    defer disk.deinit();
    var s = try Store.open(a, &disk, 2);
    defer s.deinit();
    try applyScript(&s, 0, 6);
    try s.flush();
}

test "memory exhaustion at every allocation: only OutOfMemory, never a leak" {
    try testing.checkAllAllocationFailures(testing.allocator, scenario, .{});
}
```

The scenario opens a store, applies six operations and flushes: every allocation in `open`, `put`, `del` and `flush` is made to fail in turn. I wrote `put` in the order of §27.6 from the start, and this test found no bug in it; the order is the thing it protects (append the record first and a failure in between would leave log and memory disagreeing), and Exercise 6 shows that the test does notice a mistake. A second test targets `put` alone: for each of the first eight allocations it makes the call fail and checks that the *old value is still there*, which `checkAllAllocationFailures` does not look at.

**Inject the failure you cannot cause.** The disk will not fail `fsync` on request, so `SimDisk` has a switch for it (`fail_sync`). The power cannot be cut at a chosen byte, so `SimDisk.image` and `--crash-after-bytes` do it. The general recipe: put a seam where the outside world enters (the `File` interface here), and write a stand-in that fails on command. The seam costs one `comptime` type parameter.

A list of the failures this chapter's tests cover, so that you can see the gaps:

| failure | covered by | not covered |
|---|---|---|
| out of memory at any allocation | `checkAllAllocationFailures`, the `put` test | allocation failure inside the standard library's own I/O |
| power cut at any byte, 2 models | exhaustive test, `crashfuzz.py` | reordered writes |
| unsynced data lost | batching test | a disk that lies about flushing |
| `fsync` fails | poison test | the *kernel's* behaviour after a failed `fsync` |
| bit flip in the log | the middle-bit test | silent corruption of a *valid* record that still passes its checksum |
| process killed | `signals.py` | |
| service hangs | `kvlog watch` | a heartbeat that lies |
| disk full | not tested (`NoSpace` is classified, not provoked) | |

## 27.12 Exercises

Solutions are in `book_003/exercises/solutions/ch27/` (listed in [the solutions index](../../exercises/solutions/README.md)) (a program or a written answer for each; `check_ch27.py` runs them). Try them first.

**Guided exercises**

1. **A closed error set.** Write a `classify` function over every member of `sys.Error` returning one of `retry_now`, `retry_later`, `give_up`, `bug`, with a `switch` that has no `else`. Then write a second copy that leaves one prong out and confirm that it does not compile, and that the message names the missing error. (`ex1_classify.zig`, `ex1_missing.zig`)
2. **Predict the order.** `ex2_order.zig` has a function with `defer`s and `errdefer`s in two nested scopes. For `n = 0`, `1` and `2`, write down the order of the lines it prints, then run it. (`ex2_order.zig`)
3. **Copy without losing a byte.** Write a program that copies standard input to standard output and is correct when standard output is a *non-blocking* pipe that a slow reader drains. Test it with 3 MB, and test a naive version (one `write` per `read`) to see it fail. (`ex3_copy.zig`)
4. **Atomic replace.** Write `replace(path, bytes)` so that a crash leaves either the old contents or the new, never a mixture: write a temporary file, `fsync` it, `rename` it over the target, `fsync` the directory. Prove the *order* of the system calls with `strace -e trace=open,openat,write,fsync,rename`. (`ex4_atomic.zig`)
5. **Equal jitter.** Implement the "equal jitter" variant (half the ceiling fixed, half random) for base 50 ms and cap 400 ms. Check over 1,000 draws per attempt that every delay lies between half the ceiling and the ceiling. (`ex5_backoff.zig`)
6. **No leaks, whatever fails.** Write a test that opens a `Store` over a non-empty log image, does a `put` and a `del`, and passes `checkAllAllocationFailures`. Then remove one `deinit` and confirm that the test notices. (`ex6_oom_test.zig`)

**Independent challenge: crash-safe compaction.** The log only grows. Write `compact FILE`, which rewrites the log keeping only the live records, such that a crash at *any* moment leaves a file that recovers to the same data. Test it by stopping the process at three points (while writing the new file, after the new file is durable but before the rename, after the rename) and checking `kvlog dump` each time; the next run must also clean up whatever the crash left. (`challenge_compact.zig`)

**Documentation exercise.** Read `man 7 pipe`. What is `PIPE_BUF`, and what does the page promise about writes of at most that size and of more? What is the default capacity? Verify each answer with a program or a command rather than trusting the page. (`doc-answers.md`)

## 27.13 What to carry forward

- A failure is a value with a type. Close the error set, switch without `else`, and decide per error whether to retry, wait, give up or fix the code.
- Put the `errdefer` right after the acquisition. Make operations all-or-nothing by doing everything fallible first and committing last.
- `write` and `read` return counts, and calls get interrupted. Loop on the count; treat `EINTR` and `EAGAIN` as "again, perhaps after waiting".
- Process death and power loss are different failures. Only `fsync` (and `fsync` on the directory) addresses the second. A durability setting is a statement of what you may lose.
- Make crash consistency testable: a seam for the file, a stand-in that can be cut at every byte, an oracle written from the format alone, and a control that proves the test can fail.
- Retry with a bound, a cap, jitter and only what is idempotent. A timeout does not tell you whether the work happened.
- Graceful shutdown is an optimisation; recovery is the guarantee. Wait for signals and input in one `poll`.
- A hung process is not an exited process. Make liveness observable and make a watchdog decide.

What I did not do: cut real power, test a failing real disk, model reordered writes, provoke `ENOSPC`, test the kernel's `fsync`-failure semantics, or build a heartbeat that depends on progress. Where those matter, the tests here are a floor, not a certificate. **Chapter 28** turns from "does it survive" to "how fast is it".
