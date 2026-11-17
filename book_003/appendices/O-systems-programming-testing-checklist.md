# Appendix O — Systems Programming Testing Checklist

A checklist for the tests of a systems component (a library, a utility, a service, a boot program), with the habits the chapters of this book rely on. The point of the list is that systems code fails in ways unit tests alone do not see: bad input, short reads, crashed children, hung guests, machines that are busier than yours. Every item names the chapter where it is applied, and the three mechanical ones below are executed by `make test` so that the checklist is itself tested. Official sources: the Zig language reference (`test` blocks, `std.testing`) and `zig build -h`; `man 1 timeout`, `man 1 strace`, `man 1 gdb`. The workshop is [Chapter 4](../chapters/04-building-the-development-workshop/README.md); reliability and failure handling is Chapter 27 of this book (not yet written when this appendix was: referred to by number only).

<!-- diagrams: 1 -->

## O.1 The test pyramid used in this book

```text
            ┌──────────────────────────┐   a real machine or emulator: QEMU boot test, 127.0.0.1 server and client,
            │ system test (slowest)    │   a forked supervisor with real children; run under `timeout`
         ┌──┴──────────────────────────┴──┐
         │ model test / fuzz / differential │   random operation sequences through the implementation and a simple model
      ┌──┴────────────────────────────────┴──┐   (or an independent second implementation): diff the results
      │ unit tests: `test` blocks, std.testing │   fast, deterministic, no I/O: run on every build
      └────────────────────────────────────────┘
   + controls: a broken variant that the tests MUST reject          + the prose: every shown output is re-run
```

## O.2 The checklist

| # | Ask | Applied in |
|---|---|---|
| 1 | Does every function with a contract have a `test` block, including the failure paths (`expectError`)? | all chapters; [Chapter 3](../chapters/03-zig-for-systems-programming/README.md) |
| 2 | Is there a **control**: a deliberately broken version that the suite must reject? (A suite that cannot fail proves nothing.) | [Chapter 7](../chapters/07-memory-allocators/README.md) (three broken free lists), Chapters 10, 13, 14, 15 |
| 3 | Is there a randomized sequence test against a model, and is its seed printed so a failure can be replayed? | [Chapter 10](../chapters/10-files-and-filesystems/README.md) (fuzz against a model), [Chapter 14](../chapters/14-interprocess-communication/README.md) |
| 4 | Is there an **independent** check: a second implementation written from the layout table, or a standard tool (`sfdisk`, `dig`, `tshark`, `readelf`)? | Chapters [10](../chapters/10-files-and-filesystems/README.md), [11](../chapters/11-storage-and-block-devices/README.md), [13](../chapters/13-networking/README.md) |
| 5 | Does the test run **without root**? (no sudo, no mount, no loop devices; image files, user-space tools, emulators) | [Chapter 10](../chapters/10-files-and-filesystems/README.md), [Chapter 11](../chapters/11-storage-and-block-devices/README.md) |
| 6 | Is every external call bounded by `timeout`, and every wait by a deadline? | Chapters [15](../chapters/15-services-and-process-supervision/README.md), [16](../chapters/16-understanding-the-boot-process/README.md)–[18](../chapters/18-interrupts-and-exceptions/README.md) |
| 7 | Are ports fixed, documented and unique per chapter, listeners bound to `127.0.0.1`, and servers stopped by a `trap` even on failure? | [Chapter 13](../chapters/13-networking/README.md), [Appendix M](M-networking-reference.md) |
| 8 | Is the exit status of the emulator part of the result (`isa-debug-exit`)? Are crashes turned into failures (`-no-reboot`)? | [Appendix K](K-qemu-setup-and-debugging.md) |
| 9 | Does the output avoid machine-dependent values (addresses, pids, timings), or say "not pinned"? | all chapters |
| 10 | Are the versions that the expected output depends on recorded (Zig 0.17.1, gcc, QEMU)? | every Makefile header |
| 11 | Is it said, in the text, what was **not** run? | every chapter's caveats |
| 12 | Are build products ignored by version control and removed by `make clean`? | every chapter |

## O.3 Three of the items, executed

**Formatting is a check** (item 12's cousin): `zig fmt --check` fails if any file is unformatted. It passes on the sources of these samples:

<!-- run: sh -c 'cd samples && zig fmt --check zigref/src zigref/build.zig control.zig layout.zig sysnums.zig cabi_lib.zig uefi_hello.zig hello_cross.zig && echo formatted' -->
```text
formatted
```

**A control must fail** (item 2). `samples/control.zig` is wrong on purpose; the test runner has to say so with a nonzero exit status:

<!-- run: sh -c 'cd samples && zig test control.zig >/dev/null 2>&1; echo "control exit status: $?"' -->
```text
control exit status: 1
```

**No root** (item 5). The tests of this book run as an ordinary user, which is also why some chapters can show only that an operation is *refused*:

<!-- run: sh -c 'test "$(id -u)" -ne 0 && echo "running unprivileged"' -->
```text
running unprivileged
```

And the suite that goes with the reference examples passes:

<!-- run: sh -c 'zig test samples/zigref/src/refs.zig 2>&1 | tail -1' -->
```text
All 6 tests passed.
```

## O.4 Before you ship a component

Run the unit tests in `Debug` **and** `ReleaseSafe` (some bugs only show with optimization; Chapter 18's kernel needs `ReleaseSafe` to compile at all); run the model test with several seeds; run it once on a deliberately loaded machine (timeouts and ordering assumptions break first); read your own output as the stranger who will debug it at night; and write down, in the component's documentation ([Appendix P](P-project-documentation-template.md)), what the tests do **not** cover.
