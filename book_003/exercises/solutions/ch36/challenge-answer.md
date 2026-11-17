# Independent challenge: `ztimer_reschedule`

`challenge.patch` adds `ztimer_reschedule(t, handle, new_deadline)` to the whole stack, in the order a real change goes:

1. **The core** (`reschedule` in `ztimer.zig`): check the handle like `cancel` does, set the deadline, and restore the heap order in **both**
   directions (a timer moved earlier must go up, one moved later must go down; `sift_down` then `sift_up` does both: only one of them moves it).
   The rescheduled timer takes a new sequence number: for ties it counts as newly added. That is a *decision*, written in the header.
2. **The C interface** and the header: the declaration with its comment, `ZTIMER_ABI_MINOR` 1, the ABI version the library reports, and the package and file version (`libztimer.so.1.1.0`, `build.zig.zon` 1.1.0; the soname stays `libztimer.so.1`).
3. **The version script**: the new function is in a **new node**, `ZTIMER_1.1`, that depends on `ZTIMER_1.0`; the old names are now listed one by
   one in `ZTIMER_1.0` (a pattern `ztimer_*` would have put the new function in 1.0).
4. **The tests**: the driver and the model get a `resched` command, the acceptance test gets a fixed case and random commands, and `ztimer.symbols` gets the name.

Result: the acceptance test passes (54 checks, against 53 before), the library exports ten symbols, nine at `ZTIMER_1.0` and `ztimer_reschedule`
at `ZTIMER_1.1`, and **a program linked against 1.0 still runs, unchanged, against the 1.1 library** (the old binary of exercise 1 is run with
`LD_LIBRARY_PATH` pointing at the new library): that is the compatibility promise, tested.

```values
accepted = yes
checks = 54
reschedule_version = ZTIMER_1.1
old_binary_runs_against_new_library = yes
abi_version = 1.1
shared_file = libztimer.so.1.1.0
```
