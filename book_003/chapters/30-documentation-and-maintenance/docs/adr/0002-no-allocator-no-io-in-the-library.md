# ADR 0002: No allocator and no I/O in the library

Status: Accepted
Date: 2026-11-10

## Context

Users want to count bytes in a service, in a test and in code that has neither a file system nor a heap. Zig functions that allocate take an
allocator, and functions that read take a reader; both spread through every caller.

## Decision

`tally.zig` takes slices and a small struct (`Counter`) that the caller owns. It never allocates and never reads or writes a file.

## Consequences

* It works freestanding and under every allocator without a parameter for either.
* Reading a file in blocks is the caller's job; `Counter.feed` exists so that this is easy to do correctly.
* A feature that needs memory proportional to the input (for example, a list of the longest lines) cannot be added to this library;
  it would go in a separate package.
