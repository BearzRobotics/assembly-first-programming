# ADR 0001: One library, two front ends

Status: Accepted
Date: 2026-11-10

## Context

We want a command line tool and a library that C programs can link. The first prototype had the counting loop inside the tool, and a
copy of it in the C interface; the two copies disagreed about white space within a week.

## Decision

All counting logic lives in `src/tally.zig`. `src/main.zig` and `src/capi.zig` only translate: arguments to calls, results to text or to C
structures.

## Consequences

* A fix to the counting rules is made once.
* The library's public API is the thing that must be kept stable; the tool and the C interface follow from it.
* Behaviour that only the tool has (printing, files, exit statuses) is not reusable from the library; that is accepted.
