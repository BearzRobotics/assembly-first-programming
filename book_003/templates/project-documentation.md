# PROJECT NAME

One sentence: what it is and who it is for.

## 1. Status

Version, date, and one line of honesty: what works, what is experimental, what is missing.

## 2. Build and run

Exact commands, copy-pasteable, for a clean machine. Pinned versions (Zig, C compiler, QEMU, other tools). Anything that needs root or special hardware, stated first.

## 3. Interface

For a library: the public API (every exported function, its arguments, results, errors). For a utility: usage line, options, exit statuses, standard input and output behaviour. For a service: configuration, sockets, signals handled, files written. For a boot program: the boot interface it uses and the output device.

## 4. Memory and resource ownership

Who allocates, who frees, with which allocator. Descriptors, processes, mappings: who closes, kills, unmaps. What happens on failure half-way.

## 5. Errors and failure behaviour

The error set. What the caller must handle. What the component does when its input is malformed, its resources run out, or its peer disappears.

## 6. ABI and compatibility

Layout of exported structures (offsets and sizes), calling convention, byte order, the version number and what changes it, what a newer or older peer sees. Platforms and targets covered and not covered.

## 7. Design

The pieces and how they fit (one diagram). The decisions that were not obvious, each with the alternative that was rejected and why. Invariants the code relies on.

## 8. Tests

What the tests check, how to run them, the control that must fail, the independent check, the seeds. What they do not cover.

## 9. Security

Trust boundaries, what is validated, what privileges are needed, known risks.

## 10. Packaging and release

Files installed, versions, changelog, how to report a bug.

## 11. Not run, not verified

An explicit list of what was not tested (platforms, hardware, loads) and claims taken from documentation without an experiment.
