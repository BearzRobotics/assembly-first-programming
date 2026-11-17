# ADR 0001: The ring has a fixed capacity and the caller picks the overflow policy

Status: Accepted
Date: 2026-11-18

## Context

The ring is used where allocation is not allowed (interrupt handlers, bare-metal code). Growing on demand needs an allocator; what to do
with a full queue (refuse, block, drop the oldest) differs by caller.

## Decision

Storage is provided by the caller and never grows. `push` returns false when full; `pushOverwrite` is the explicit drop-the-oldest form.

## Consequences

* No allocator, no hidden failure: a full ring is visible in the return value.
* A user who needs growth wraps the ring or uses another structure.
* The type is not thread safe; that is documented, not enforced.
