# Challenge: a shared-memory ring buffer with futexes

`ring.zig`: a single-producer single-consumer ring of 1024 `u32` slots in a `memfd` page, 2,000,000 numbers through it
(`sum matches: true`). Free-running `head` and `tail` counters (items = `tail - head`) mean no separate full/empty flag.
The sleep protocol is the heart: set my "sleeping" flag, look **once more** at the condition, only then `futex_wait` on
the word the other side changes (waiting only while it still has the value I saw); the other side, after publishing,
checks the flag and calls `futex_wake`. The second look closes the window in which a wake could arrive between "the ring is
empty" and "go to sleep". The flag stores and the publishing stores are sequentially consistent so that the flag load
cannot be satisfied before the publishing store is visible (on x86 a plain store followed by a load can be reordered).
Verified by the sum, run through the full test many times; it is a **test, not a proof**: the chapter says so.
