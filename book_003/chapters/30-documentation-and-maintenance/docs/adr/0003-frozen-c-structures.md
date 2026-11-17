# ADR 0003: Frozen C structures

Status: Accepted
Date: 2026-11-17

## Context

Version 1.1.0 wanted a new counter, `max_line`. C callers allocate `TallyCounts` themselves, so adding a field would make old binaries
write past their buffer. We checked (`abi_demo.sh wrong` in the repository): a C program compiled against the 1.0.0 header, run with the changed library, had the 8 bytes behind its structure overwritten.

## Decision

A published `extern struct` is never changed. New fields get a new structure (`TallyCountsEx`) and a new function (`tally_count_ex`);
the old function keeps filling the old structure.

## Consequences

* Old binaries keep working on every 1.x library.
* The C interface grows by pairs; in a major release the old pair may be removed after deprecation.
* The Zig `Counts` struct is not frozen (Zig callers recompile), so it gained `max_line` directly.
