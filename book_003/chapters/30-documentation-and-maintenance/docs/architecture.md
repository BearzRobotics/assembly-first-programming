# Architecture

```text
  src/main.zig            src/capi.zig                 docs/, man/
  command line tool       C interface (libtally.so)    written by hand, checked by tools/
       |                        |
       +-----------+------------+
                   v
             src/tally.zig  --  the library: Counts, count, add, total_of, Counter, parseConfig
             (no allocator, no I/O, no global state)
```

* **One library, two front ends.** The tool and the C interface contain no counting logic; both call `tally.zig`. A bug fixed there is
  fixed everywhere ([ADR 0001](adr/0001-one-library-two-front-ends.md)).
* **No allocator, no I/O in the library.** The caller owns every byte: the library can run in a service, a test or freestanding code
  ([ADR 0002](adr/0002-no-allocator-no-io-in-the-library.md)).
* **The C structures are frozen.** A published `extern struct` is never changed; new fields get a new structure
  ([ADR 0003](adr/0003-frozen-c-structures.md)).
* **State** lives in `Counter` (three words). There are no globals, so two threads may count at once with two counters.

How a release is made is in [maintenance](maintenance.md); what may change in it is in the [compatibility policy](compat.md).
